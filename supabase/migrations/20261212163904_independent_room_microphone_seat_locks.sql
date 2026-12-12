create table if not exists public.room_mic_locks(
  room_id uuid not null references public.rooms(id) on delete cascade,
  seat_number smallint not null check(seat_number between 1 and 30),
  primary key(room_id,seat_number)
);
alter table public.room_mic_locks enable row level security;
revoke all on public.room_mic_locks from anon,authenticated;
grant select on public.room_mic_locks to authenticated;
drop policy if exists room_mic_locks_read_room_members on public.room_mic_locks;
create policy room_mic_locks_read_room_members on public.room_mic_locks
for select to authenticated using (
  exists(select 1 from public.room_members rm where rm.room_id=room_mic_locks.room_id and rm.user_id=auth.uid())
  or exists(select 1 from public.rooms r where r.id=room_mic_locks.room_id and r.owner_id=auth.uid())
);

create or replace function public.set_room_mic_seat_lock(p_room_id uuid,p_seat_number smallint,p_locked boolean)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_actor text; v_count smallint;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select mic_count into v_count from public.rooms where id=p_room_id;
  if v_count is null then raise exception 'Room not found'; end if;
  if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=auth.uid())
     and not exists(select 1 from public.rooms where id=p_room_id and owner_id=auth.uid()) then
    raise exception 'Join the room before managing microphone locks';
  end if;
  v_actor:=coalesce(private.agency_role_for_room(p_room_id,auth.uid()),
    (select staff_role from public.room_members where room_id=p_room_id and user_id=auth.uid()),'member');
  if v_actor not in ('agent','assistant','moderator') then raise exception 'Only agency staff can lock microphone seats'; end if;
  if p_seat_number<1 or p_seat_number>v_count then raise exception 'Invalid microphone seat'; end if;
  if p_locked then
    if exists(select 1 from public.room_members where room_id=p_room_id and seat_number=p_seat_number) then
      raise exception 'Remove the member from this microphone before locking it';
    end if;
    insert into public.room_mic_locks(room_id,seat_number) values(p_room_id,p_seat_number)
      on conflict(room_id,seat_number) do nothing;
  else
    delete from public.room_mic_locks where room_id=p_room_id and seat_number=p_seat_number;
  end if;
end $$;
revoke all on function public.set_room_mic_seat_lock(uuid,smallint,boolean) from public,anon;
grant execute on function public.set_room_mic_seat_lock(uuid,smallint,boolean) to authenticated;

create or replace function private.take_room_seat(target_room uuid,target_seat smallint)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare seats smallint; room_state text; is_locked boolean; staff text; admin_mute boolean; v_owner uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select mic_count,status,mic_locked,owner_id into seats,room_state,is_locked,v_owner from public.rooms where id=target_room;
  if not found or room_state<>'open' then raise exception 'Room is not open'; end if;
  if exists(select 1 from public.room_bans where room_id=target_room and user_id=auth.uid() and (expires_at is null or expires_at>now())) then raise exception 'You are banned from this room'; end if;
  select staff_role,admin_muted into staff,admin_mute from public.room_members where room_id=target_room and user_id=auth.uid();
  if not found then raise exception 'Join the room before taking a microphone'; end if;
  if admin_mute then raise exception 'Your microphone is muted by room staff'; end if;
  if is_locked and coalesce(staff,'member')='member' and auth.uid()<>v_owner then raise exception 'Room microphones are locked'; end if;
  if target_seat<1 or target_seat>seats then raise exception 'Seat is not available'; end if;
  if exists(select 1 from public.room_mic_locks where room_id=target_room and seat_number=target_seat) then raise exception 'This microphone seat is locked'; end if;
  insert into public.room_members(room_id,user_id,member_role,seat_number,is_muted)
    values(target_room,auth.uid(),'speaker',target_seat,false)
    on conflict(room_id,user_id) do update set member_role='speaker',seat_number=excluded.seat_number,is_muted=false;
end $$;

create or replace function public.assign_room_seat(p_room_id uuid,p_user_id uuid,p_seat_number smallint)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_owner uuid; v_actor text; v_target text; v_muted boolean; v_locked boolean; v_mic_count smallint; v_agency uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select owner_id,mic_locked,mic_count into v_owner,v_locked,v_mic_count from public.rooms where id=p_room_id;
 if v_owner is null then raise exception 'Room not found'; end if;
 v_agency:=private.agency_for_room(p_room_id);
 v_actor:=coalesce(private.agency_role_for_room(p_room_id,auth.uid()),(select staff_role from public.room_members where room_id=p_room_id and user_id=auth.uid()),'member');
 if auth.uid()<>v_owner then
   if v_agency is null and v_actor not in ('assistant','moderator') then raise exception 'Room microphone management permission required'; end if;
   if v_agency is not null and v_actor not in ('assistant','moderator','agent') then raise exception 'Room microphone management permission required'; end if;
 end if;
 select coalesce(private.agency_role_for_room(p_room_id,p_user_id),staff_role),admin_muted into v_target,v_muted
 from public.room_members where room_id=p_room_id and user_id=p_user_id;
 if not found then raise exception 'Target member is not in this room'; end if;
 if p_user_id=auth.uid() or p_user_id=v_owner then raise exception 'Cannot assign this microphone seat'; end if;
 if v_target='agent' then raise exception 'Cannot assign microphone seat to the agency agent'; end if;
 if (v_agency is null or v_actor<>'agent') and v_target<>'member' then raise exception 'Only the agent can assign microphone seats to staff'; end if;
 if v_muted then raise exception 'Member is muted by room staff'; end if;
 if v_locked and v_target='member' then raise exception 'Room microphones are locked'; end if;
 if p_seat_number<1 or p_seat_number>v_mic_count then raise exception 'Invalid microphone seat'; end if;
 if exists(select 1 from public.room_mic_locks where room_id=p_room_id and seat_number=p_seat_number) then raise exception 'This microphone seat is locked'; end if;
 if exists(select 1 from public.room_members where room_id=p_room_id and seat_number=p_seat_number and user_id<>p_user_id) then raise exception 'Microphone seat is occupied'; end if;
 update public.room_members set member_role='speaker',seat_number=p_seat_number,is_muted=true where room_id=p_room_id and user_id=p_user_id;
end $$;
revoke all on function public.assign_room_seat(uuid,uuid,smallint) from public,anon;
grant execute on function public.assign_room_seat(uuid,uuid,smallint) to authenticated;
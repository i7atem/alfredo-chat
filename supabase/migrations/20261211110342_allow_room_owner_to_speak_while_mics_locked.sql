create or replace function private.take_room_seat(target_room uuid, target_seat smallint)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, private
as $function$
declare seats smallint; room_state text; is_locked boolean; staff text; admin_mute boolean; v_owner uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select mic_count,status,mic_locked,owner_id into seats,room_state,is_locked,v_owner
  from public.rooms where id=target_room;
  if not found or room_state <> 'open' then raise exception 'Room is not open'; end if;
  if exists(select 1 from public.room_bans where room_id=target_room and user_id=auth.uid()
    and (expires_at is null or expires_at > now())) then raise exception 'You are banned from this room'; end if;
  select staff_role,admin_muted into staff,admin_mute
  from public.room_members where room_id=target_room and user_id=auth.uid();
  if not found then raise exception 'Join the room before taking a microphone'; end if;
  if admin_mute then raise exception 'Your microphone is muted by room staff'; end if;
  if is_locked and coalesce(staff,'member')='member' and auth.uid()<>v_owner then
    raise exception 'Room microphones are locked';
  end if;
  if target_seat<1 or target_seat>seats then raise exception 'Seat is not available'; end if;
  insert into public.room_members(room_id,user_id,member_role,seat_number,is_muted)
  values(target_room,auth.uid(),'speaker',target_seat,false)
  on conflict(room_id,user_id) do update set member_role='speaker',seat_number=excluded.seat_number,is_muted=false;
end;
$function$;

create or replace function public.set_my_room_mic_state(p_room_id uuid,p_muted boolean)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare v_admin_muted boolean; v_staff text; v_locked boolean; v_owner uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select rm.admin_muted,rm.staff_role,r.mic_locked,r.owner_id
    into v_admin_muted,v_staff,v_locked,v_owner
  from public.room_members rm join public.rooms r on r.id=rm.room_id
  where rm.room_id=p_room_id and rm.user_id=auth.uid() and rm.seat_number is not null;
  if not found then raise exception 'You are not on a microphone'; end if;
  if not p_muted and v_admin_muted then raise exception 'Your microphone is muted by room staff'; end if;
  if not p_muted and v_locked and coalesce(v_staff,'member')='member' and auth.uid()<>v_owner then
    raise exception 'Room microphones are locked';
  end if;
  update public.room_members set is_muted=p_muted where room_id=p_room_id and user_id=auth.uid();
end;
$function$;

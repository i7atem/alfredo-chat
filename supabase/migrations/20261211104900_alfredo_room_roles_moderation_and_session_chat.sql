alter table public.room_members
  add column if not exists staff_role text not null default 'member',
  add column if not exists admin_muted boolean not null default false;

alter table public.room_members drop constraint if exists room_members_staff_role_check;
alter table public.room_members add constraint room_members_staff_role_check
  check (staff_role in ('member','moderator','assistant'));

alter table public.room_members add column if not exists joined_at timestamptz not null default now();

update public.room_members
set staff_role='moderator',
    member_role=case when seat_number is null then 'listener' else 'speaker' end
where member_role='moderator' and staff_role='member';

alter table public.rooms add column if not exists mic_locked boolean not null default false;
alter table public.room_bans add column if not exists expires_at timestamptz;
create index if not exists room_bans_active_lookup on public.room_bans(room_id,user_id,expires_at);

create or replace function private.join_room_with_code(p_room_id uuid, p_access_code text default null)
returns void language plpgsql security definer
set search_path = pg_catalog, public, private, extensions
as $function$
declare r public.rooms%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if private.is_user_banned(auth.uid()) then raise exception 'Account restricted'; end if;
  select * into r from public.rooms where id=p_room_id for update;
  if not found or r.status <> 'open' then raise exception 'Room is not open'; end if;
  delete from public.room_bans where room_id=p_room_id and user_id=auth.uid()
    and expires_at is not null and expires_at <= now();
  if exists(select 1 from public.room_bans b where b.room_id=p_room_id and b.user_id=auth.uid()
    and (b.expires_at is null or b.expires_at > now())) then
    raise exception 'You are banned from this room';
  end if;
  if r.owner_id <> auth.uid() and r.is_locked then
    if r.access_code_hash is null or p_access_code is null
       or extensions.crypt(p_access_code,r.access_code_hash) <> r.access_code_hash then
      raise exception 'ROOM_CODE_REQUIRED';
    end if;
  elsif r.owner_id <> auth.uid() and not r.is_public
    and not exists(select 1 from public.room_members where room_id=p_room_id and user_id=auth.uid()) then
    raise exception 'This is a private room';
  end if;
  insert into public.room_members(room_id,user_id,member_role,joined_at,seat_number,is_muted,admin_muted,can_chat,room_banned)
  values(p_room_id,auth.uid(),'listener',now(),null,true,false,true,false)
  on conflict(room_id,user_id) do update set joined_at=now(),member_role='listener',
    seat_number=null,is_muted=true,admin_muted=false,can_chat=true,room_banned=false;
end;
$function$;

create or replace function private.take_room_seat(target_room uuid, target_seat smallint)
returns void language plpgsql security definer
set search_path = pg_catalog, public, private
as $function$
declare seats smallint; room_state text; is_locked boolean; staff text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select mic_count,status,mic_locked into seats,room_state,is_locked from public.rooms where id=target_room;
  if not found or room_state <> 'open' then raise exception 'Room is not open'; end if;
  if exists(select 1 from public.room_bans where room_id=target_room and user_id=auth.uid()
    and (expires_at is null or expires_at > now())) then raise exception 'You are banned from this room'; end if;
  select staff_role into staff from public.room_members where room_id=target_room and user_id=auth.uid();
  if not found then raise exception 'Join the room before taking a microphone'; end if;
  if is_locked and coalesce(staff,'member')='member' then raise exception 'Room microphones are locked'; end if;
  if target_seat<1 or target_seat>seats then raise exception 'Seat is not available'; end if;
  insert into public.room_members(room_id,user_id,member_role,seat_number,is_muted)
  values(target_room,auth.uid(),'speaker',target_seat,false)
  on conflict(room_id,user_id) do update set member_role='speaker',seat_number=excluded.seat_number,is_muted=false;
end;
$function$;

create or replace function public.set_my_room_mic_state(p_room_id uuid, p_muted boolean)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $function$
declare v_admin_muted boolean; v_staff text; v_locked boolean;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select rm.admin_muted,rm.staff_role,r.mic_locked into v_admin_muted,v_staff,v_locked
  from public.room_members rm join public.rooms r on r.id=rm.room_id
  where rm.room_id=p_room_id and rm.user_id=auth.uid() and rm.seat_number is not null;
  if not found then raise exception 'You are not on a microphone'; end if;
  if not p_muted and v_admin_muted then raise exception 'Your microphone is muted by room staff'; end if;
  if not p_muted and v_locked and coalesce(v_staff,'member')='member' then raise exception 'Room microphones are locked'; end if;
  update public.room_members set is_muted=p_muted where room_id=p_room_id and user_id=auth.uid();
end;
$function$;

create or replace function public.set_room_staff_role(p_room_id uuid,p_user_id uuid,p_staff_role text)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $function$
declare v_owner uuid; v_actor text; v_target text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_staff_role not in ('member','moderator','assistant') then raise exception 'Invalid room role'; end if;
  select owner_id into v_owner from public.rooms where id=p_room_id;
  if v_owner is null then raise exception 'Room not found'; end if;
  select staff_role into v_actor from public.room_members where room_id=p_room_id and user_id=auth.uid();
  select staff_role into v_target from public.room_members where room_id=p_room_id and user_id=p_user_id;
  if v_target is null then raise exception 'Target member is not in this room'; end if;
  if p_user_id=v_owner or p_user_id=auth.uid() then raise exception 'Cannot change this room role'; end if;
  if auth.uid()=v_owner then
    null;
  elsif coalesce(v_actor,'member')='assistant' and p_staff_role='moderator' and coalesce(v_target,'member')='member' then
    null;
  else
    raise exception 'Room role assignment permission required';
  end if;
  if auth.uid()<>v_owner and (p_staff_role='assistant' or coalesce(v_target,'member')<>'member') then
    raise exception 'Assistant cannot assign or change assistant roles';
  end if;
  update public.room_members set staff_role=p_staff_role where room_id=p_room_id and user_id=p_user_id;
end;
$function$;

create or replace function public.moderate_room_member(
  p_room_id uuid,p_user_id uuid,p_action text,p_duration_minutes integer default null,p_reason text default ''
)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $function$
declare v_owner uuid; v_actor text; v_target text; v_expiry timestamptz;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_action not in ('mute','unmute','remove_mic','kick') then raise exception 'Invalid moderation action'; end if;
  select owner_id into v_owner from public.rooms where id=p_room_id;
  if v_owner is null then raise exception 'Room not found'; end if;
  select staff_role into v_actor from public.room_members where room_id=p_room_id and user_id=auth.uid();
  select staff_role into v_target from public.room_members where room_id=p_room_id and user_id=p_user_id;
  if v_target is null then raise exception 'Target member is not in this room'; end if;
  if p_user_id=auth.uid() or p_user_id=v_owner then raise exception 'Cannot moderate this member'; end if;
  if auth.uid()<>v_owner and coalesce(v_actor,'member') not in ('assistant','moderator') then
    raise exception 'Room moderation permission required';
  end if;
  if auth.uid()<>v_owner and coalesce(v_target,'member')<>'member' then
    raise exception 'Helpers cannot moderate other room staff';
  end if;
  if p_action='mute' then
    update public.room_members set admin_muted=true,is_muted=true where room_id=p_room_id and user_id=p_user_id;
  elsif p_action='unmute' then
    update public.room_members set admin_muted=false,is_muted=true where room_id=p_room_id and user_id=p_user_id;
  elsif p_action='remove_mic' then
    update public.room_members set seat_number=null,member_role='listener',is_muted=true where room_id=p_room_id and user_id=p_user_id;
  elsif p_action='kick' then
    if p_duration_minutes is not null and p_duration_minutes not in (5,10,60,1440) then raise exception 'Invalid kick duration'; end if;
    v_expiry := case when p_duration_minutes is null then null else now()+make_interval(mins=>p_duration_minutes) end;
    insert into public.room_bans(room_id,user_id,created_by,reason,expires_at)
    values(p_room_id,p_user_id,auth.uid(),coalesce(p_reason,''),v_expiry)
    on conflict(room_id,user_id) do update set created_by=excluded.created_by,reason=excluded.reason,
      expires_at=excluded.expires_at,created_at=now();
    delete from public.room_members where room_id=p_room_id and user_id=p_user_id;
  end if;
end;
$function$;

create or replace function public.set_room_mic_lock(p_room_id uuid,p_locked boolean)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $function$
declare v_owner uuid; v_actor text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select owner_id into v_owner from public.rooms where id=p_room_id;
  if v_owner is null then raise exception 'Room not found'; end if;
  select staff_role into v_actor from public.room_members where room_id=p_room_id and user_id=auth.uid();
  if auth.uid()<>v_owner and coalesce(v_actor,'member') not in ('assistant','moderator') then
    raise exception 'Room microphone lock permission required';
  end if;
  update public.rooms set mic_locked=p_locked,updated_at=now() where id=p_room_id;
  if p_locked then
    update public.room_members set is_muted=true
    where room_id=p_room_id and seat_number is not null and staff_role='member';
  end if;
end;
$function$;

drop policy if exists room_messages_read on public.room_messages;
create policy room_messages_read on public.room_messages for select to authenticated
using (exists(
  select 1 from public.room_members rm
  where rm.room_id=room_messages.room_id and rm.user_id=(select auth.uid())
    and room_messages.created_at >= rm.joined_at
));

revoke all on function public.set_room_staff_role(uuid,uuid,text) from public, anon;
revoke all on function public.moderate_room_member(uuid,uuid,text,integer,text) from public, anon;
revoke all on function public.set_room_mic_lock(uuid,boolean) from public, anon;
grant execute on function public.set_room_staff_role(uuid,uuid,text) to authenticated;
grant execute on function public.moderate_room_member(uuid,uuid,text,integer,text) to authenticated;
grant execute on function public.set_room_mic_lock(uuid,boolean) to authenticated;

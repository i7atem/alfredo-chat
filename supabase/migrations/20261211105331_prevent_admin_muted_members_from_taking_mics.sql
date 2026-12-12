create or replace function private.take_room_seat(target_room uuid, target_seat smallint)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, private
as $function$
declare seats smallint; room_state text; is_locked boolean; staff text; admin_mute boolean;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select mic_count,status,mic_locked into seats,room_state,is_locked
  from public.rooms where id=target_room;
  if not found or room_state <> 'open' then raise exception 'Room is not open'; end if;
  if exists(select 1 from public.room_bans where room_id=target_room and user_id=auth.uid()
    and (expires_at is null or expires_at > now())) then raise exception 'You are banned from this room'; end if;
  select staff_role,admin_muted into staff,admin_mute
  from public.room_members where room_id=target_room and user_id=auth.uid();
  if not found then raise exception 'Join the room before taking a microphone'; end if;
  if admin_mute then raise exception 'Your microphone is muted by room staff'; end if;
  if is_locked and coalesce(staff,'member')='member' then raise exception 'Room microphones are locked'; end if;
  if target_seat<1 or target_seat>seats then raise exception 'Seat is not available'; end if;
  insert into public.room_members(room_id,user_id,member_role,seat_number,is_muted)
  values(target_room,auth.uid(),'speaker',target_seat,false)
  on conflict(room_id,user_id) do update set member_role='speaker',seat_number=excluded.seat_number,is_muted=false;
end;
$function$;

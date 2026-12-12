create or replace function public.assign_room_seat(
  p_room_id uuid,
  p_user_id uuid,
  p_seat_number smallint
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare v_owner uuid; v_actor text; v_target text; v_muted boolean; v_locked boolean; v_mic_count smallint;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select owner_id,mic_locked,mic_count into v_owner,v_locked,v_mic_count
  from public.rooms where id=p_room_id;
  if v_owner is null then raise exception 'Room not found'; end if;
  select staff_role into v_actor from public.room_members where room_id=p_room_id and user_id=auth.uid();
  if auth.uid()<>v_owner and coalesce(v_actor,'member') not in ('assistant','moderator') then
    raise exception 'Room microphone management permission required';
  end if;
  select staff_role,admin_muted into v_target,v_muted
  from public.room_members where room_id=p_room_id and user_id=p_user_id;
  if not found then raise exception 'Target member is not in this room'; end if;
  if p_user_id=auth.uid() or p_user_id=v_owner then raise exception 'Cannot assign this microphone seat'; end if;
  if auth.uid()<>v_owner and coalesce(v_target,'member')<>'member' then
    raise exception 'Helpers cannot assign microphone seats to other helpers';
  end if;
  if v_muted then raise exception 'Member is muted by room staff'; end if;
  if v_locked and coalesce(v_target,'member')='member' then raise exception 'Room microphones are locked'; end if;
  if p_seat_number<1 or p_seat_number>v_mic_count then raise exception 'Invalid microphone seat'; end if;
  if exists(select 1 from public.room_members where room_id=p_room_id and seat_number=p_seat_number and user_id<>p_user_id) then
    raise exception 'Microphone seat is occupied';
  end if;
  update public.room_members set member_role='speaker',seat_number=p_seat_number,is_muted=false
  where room_id=p_room_id and user_id=p_user_id;
end;
$function$;
revoke all on function public.assign_room_seat(uuid,uuid,smallint) from public,anon;
grant execute on function public.assign_room_seat(uuid,uuid,smallint) to authenticated;

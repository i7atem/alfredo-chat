create or replace function public.set_room_mic_lock(p_room_id uuid,p_locked boolean)
returns void
language plpgsql
security definer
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
    where room_id=p_room_id and seat_number is not null and staff_role='member' and user_id<>v_owner;
  end if;
end;
$function$;

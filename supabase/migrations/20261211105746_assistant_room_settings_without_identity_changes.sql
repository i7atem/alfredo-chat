create or replace function public.update_room_settings_by_staff(
  p_room_id uuid,
  p_description text,
  p_welcome_message text,
  p_announcement text,
  p_mic_count smallint,
  p_is_public boolean,
  p_background_key text,
  p_entrance_effect text,
  p_mic_frame text
)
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
  if auth.uid()<>v_owner and coalesce(v_actor,'member')<>'assistant' then
    raise exception 'Assistant room settings permission required';
  end if;
  if char_length(coalesce(p_description,''))>300 then raise exception 'Description is too long'; end if;
  if char_length(coalesce(p_welcome_message,''))>180 or char_length(coalesce(p_announcement,''))>180 then
    raise exception 'Room message is too long';
  end if;
  if p_mic_count<1 or p_mic_count>30 then raise exception 'Microphone count must be between 1 and 30'; end if;
  if p_background_key not in ('aurora','mountains','night_sky','ocean','forest','desert','city','purple','lake','galaxy') then
    raise exception 'Invalid room background';
  end if;
  if p_entrance_effect not in ('none','sparkle','gold','purple') then raise exception 'Invalid entrance effect'; end if;
  if p_mic_frame not in ('default','gold','purple','diamond') then raise exception 'Invalid microphone frame'; end if;
  update public.rooms set
    description=coalesce(p_description,''),
    welcome_message=coalesce(p_welcome_message,''),
    announcement=coalesce(p_announcement,''),
    mic_count=p_mic_count,
    is_public=p_is_public,
    background_key=p_background_key,
    entrance_effect=p_entrance_effect,
    mic_frame=p_mic_frame,
    updated_at=now()
  where id=p_room_id;
end;
$function$;

revoke all on function public.update_room_settings_by_staff(uuid,text,text,text,smallint,boolean,text,text,text) from public,anon;
grant execute on function public.update_room_settings_by_staff(uuid,text,text,text,smallint,boolean,text,text,text) to authenticated;

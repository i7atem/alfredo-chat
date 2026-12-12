-- Keep each user's public account ID and their one personal/agency room ID identical.
-- Room title and cover are intentionally independent after initial room creation.

create or replace function private.create_default_room_for_profile()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
begin
  insert into public.rooms(owner_id, room_code, name, description, mic_count, is_public, status, cover_url)
  values(
    new.id,
    new.user_code,
    coalesce(nullif(btrim(new.display_name), ''), new.user_code, 'Member'),
    '',
    8,
    true,
    'open',
    new.avatar_url
  )
  on conflict (owner_id) do nothing;
  return new;
end;
$function$;

-- Existing room names and covers are deliberately not overwritten.
update public.rooms r
set room_code = p.user_code,
    updated_at = now()
from public.profiles p
where p.id = r.owner_id
  and r.room_code is distinct from p.user_code;

create or replace function private.enforce_room_code_matches_owner()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public'
as $function$
declare
  owner_code text;
begin
  select p.user_code into owner_code
  from public.profiles p
  where p.id = new.owner_id;

  if owner_code is null then
    raise exception 'ROOM_OWNER_PROFILE_NOT_FOUND' using errcode = '23503';
  end if;

  if new.room_code is distinct from owner_code then
    raise exception 'ROOM_ID_MUST_MATCH_ACCOUNT_ID' using errcode = '23514';
  end if;

  return new;
end;
$function$;

drop trigger if exists rooms_account_id_guard on public.rooms;
create trigger rooms_account_id_guard
before insert or update of owner_id, room_code on public.rooms
for each row execute function private.enforce_room_code_matches_owner();

create or replace function private.sync_profile_user_code_to_room()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public'
as $function$
begin
  if new.user_code is distinct from old.user_code then
    update public.rooms
       set room_code = new.user_code,
           updated_at = now()
     where owner_id = new.id;
  end if;
  return new;
end;
$function$;

drop trigger if exists profiles_sync_room_account_id on public.profiles;
create trigger profiles_sync_room_account_id
after update of user_code on public.profiles
for each row execute function private.sync_profile_user_code_to_room();

create or replace function private.admin_update_room(
  p_room_id uuid,
  p_room_code text,
  p_name text,
  p_description text,
  p_status text,
  p_mic_count integer,
  p_is_public boolean,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  old_row jsonb;
  new_row jsonb;
  owner_code text;
begin
  if auth.uid() is null or not private.has_admin_permission('rooms_manage') then
    raise exception 'ADMIN_REQUIRED' using errcode='42501';
  end if;
  if p_reason is null or char_length(trim(p_reason)) < 3 or char_length(p_reason) > 1000 then
    raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023';
  end if;
  if p_name is null or char_length(trim(p_name)) not between 2 and 50 then
    raise exception 'INVALID_ROOM_NAME' using errcode='22023';
  end if;
  if p_description is null or char_length(p_description) > 300 then
    raise exception 'INVALID_ROOM_DESCRIPTION' using errcode='22023';
  end if;
  if p_status not in ('open','closed','suspended') then
    raise exception 'INVALID_ROOM_STATUS' using errcode='22023';
  end if;
  if p_mic_count not between 1 and 30 then
    raise exception 'INVALID_MIC_COUNT' using errcode='22023';
  end if;

  select p.user_code into owner_code
  from public.rooms r
  join public.profiles p on p.id = r.owner_id
  where r.id = p_room_id
  for update of r;

  if owner_code is null then
    raise exception 'ROOM_NOT_FOUND' using errcode='P0002';
  end if;
  if p_room_code is distinct from owner_code then
    raise exception 'ROOM_ID_MUST_MATCH_ACCOUNT_ID' using errcode='22023';
  end if;

  select jsonb_build_object(
    'room_code',room_code,'name',name,'description',description,
    'status',status,'mic_count',mic_count,'is_public',is_public
  ) into old_row
  from public.rooms where id=p_room_id;

  update public.rooms
  set room_code=owner_code,
      name=trim(p_name),
      description=p_description,
      status=p_status,
      mic_count=p_mic_count,
      is_public=p_is_public,
      updated_at=now()
  where id=p_room_id;

  select jsonb_build_object(
    'room_code',room_code,'name',name,'description',description,
    'status',status,'mic_count',mic_count,'is_public',is_public
  ) into new_row
  from public.rooms where id=p_room_id;

  perform private.record_admin_audit(
    'room_updated','room',p_room_id::text,trim(p_reason),
    old_row,new_row,jsonb_build_object('source','admin_panel')
  );
end;
$function$;

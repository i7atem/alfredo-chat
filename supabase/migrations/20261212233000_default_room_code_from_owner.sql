-- If a room insert omits room_code, derive it from the owner's account ID.
-- A caller cannot supply a different public room ID.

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

  if new.room_code is null or btrim(new.room_code)='' then
    new.room_code:=owner_code;
  end if;

  if new.room_code is distinct from owner_code then
    raise exception 'ROOM_ID_MUST_MATCH_ACCOUNT_ID' using errcode = '23514';
  end if;

  return new;
end;
$function$;

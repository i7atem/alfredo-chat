-- The agency is the agent's existing room. Protect that room from deletion
-- by any caller (including admins) while the agency record exists.

create or replace function private.prevent_agency_owner_room_delete()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
begin
  if exists(select 1 from public.agencies a where a.owner_id=old.owner_id) then
    raise exception 'AGENCY_ROOM_CANNOT_BE_DELETED'
      using errcode='23503';
  end if;
  return old;
end
$function$;

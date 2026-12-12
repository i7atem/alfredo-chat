create or replace function private.prevent_agency_owner_room_delete()
returns trigger
language plpgsql
security definer
set search_path='pg_catalog','public','private'
as $function$
begin
  if auth.uid() is not null
     and old.owner_id=auth.uid()
     and exists(select 1 from public.agencies a where a.owner_id=old.owner_id) then
    raise exception 'AGENCY_ROOM_CANNOT_BE_DELETED'
      using errcode='23503';
  end if;
  return old;
end
$function$;

revoke all on function private.prevent_agency_owner_room_delete() from public;

drop trigger if exists prevent_agency_owner_room_delete on public.rooms;
create trigger prevent_agency_owner_room_delete
before delete on public.rooms
for each row execute function private.prevent_agency_owner_room_delete();

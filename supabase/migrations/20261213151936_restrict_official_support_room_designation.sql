create or replace function private.guard_support_room_designation()
returns trigger language plpgsql security definer
set search_path = 'pg_catalog','public','private' as $$
begin
 if new.is_support_room is distinct from coalesce(old.is_support_room,false)
    and (auth.uid() is null or private.get_current_role()<>'super_admin') then
  raise exception 'SUPPORT_ROOM_ADMIN_ONLY' using errcode='42501';
 end if;
 if tg_op='INSERT' and new.is_support_room
    and (auth.uid() is null or private.get_current_role()<>'super_admin') then
  raise exception 'SUPPORT_ROOM_ADMIN_ONLY' using errcode='42501';
 end if;
 return new;
end $$;
drop trigger if exists guard_support_room_designation on public.rooms;
create trigger guard_support_room_designation
before insert or update of is_support_room on public.rooms
for each row execute function private.guard_support_room_designation();

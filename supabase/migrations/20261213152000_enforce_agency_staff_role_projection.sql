create or replace function private.sync_room_member_agency_role()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'private'
as $function$
declare
  v_agency uuid;
  v_role text;
begin
  v_agency := private.agency_for_room(new.room_id);

  if v_agency is null then
    -- Ordinary rooms retain their own local staff-role workflow.
    -- Reset the role only when a membership is created or moved between rooms/users.
    if tg_op = 'INSERT'
       or new.room_id is distinct from old.room_id
       or new.user_id is distinct from old.user_id then
      new.staff_role := 'member';
    end if;
    return new;
  end if;

  -- In an active agency room, staff_role is only a projection of the
  -- agency-specific team role. Direct room-member updates cannot grant ranks.
  v_role := private.agency_role_for_room(new.room_id, new.user_id);
  if v_role = 'agent' then
    new.staff_role := 'assistant';
  elsif v_role in ('assistant', 'moderator') then
    new.staff_role := v_role;
  else
    new.staff_role := 'member';
  end if;

  return new;
end
$function$;

drop trigger if exists room_members_sync_agency_role on public.room_members;

create trigger room_members_sync_agency_role
before insert or update of room_id, user_id, staff_role
on public.room_members
for each row
execute function private.sync_room_member_agency_role();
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

  -- A room-local staff role must never carry over from another room.
  -- Agency roles are derived only when the destination is that agency's own room.
  if v_agency is null then
    new.staff_role := 'member';
    return new;
  end if;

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

-- Remove any historical agency rank that may have been copied into another room.
update public.room_members rm
set staff_role = 'member'
where rm.staff_role in ('assistant', 'moderator')
  and exists (
    select 1
    from public.agency_team_roles tr
    where tr.user_id = rm.user_id
      and (
        tr.role = rm.staff_role
        or (tr.role = 'agent' and rm.staff_role = 'assistant')
      )
      and private.agency_for_room(rm.room_id) is distinct from tr.agency_id
  );
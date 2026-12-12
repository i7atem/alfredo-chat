-- When an agency host leaves, the membership row is already inactive by the time
-- this AFTER trigger runs. Do not call agency_for_room() in this branch because it
-- intentionally stops resolving the agency after the membership becomes inactive.
-- Clear only the departing host's own room, never rooms belonging to other agencies.

create or replace function private.sync_agency_membership_to_room_members()
returns trigger
language plpgsql
security definer
set search_path='pg_catalog','public','private'
as $$
begin
  if new.status='active' then
    update public.room_members rm
       set staff_role=coalesce(private.agency_role_for_room(rm.room_id,rm.user_id),'member')
      from public.rooms ro
     where ro.id=rm.room_id
       and ro.owner_id=new.host_id
       and private.agency_for_room(ro.id)=new.agency_id;
  elsif old.status='active' and new.status in ('removed','rejected') then
    update public.room_members rm
       set staff_role='member'
      from public.rooms ro
     where ro.id=rm.room_id
       and ro.owner_id=new.host_id;
  end if;
  return new;
end
$$;

update public.room_members rm
set staff_role=coalesce(private.agency_role_for_room(rm.room_id,rm.user_id),'member')
from public.rooms ro
where ro.id=rm.room_id
  and private.agency_for_room(rm.room_id) is not null;
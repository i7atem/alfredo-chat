drop policy if exists admin_permission_rooms_update on public.rooms;
create policy admin_permission_rooms_update on public.rooms as restrictive for update to authenticated
using (private.get_current_role()<>'admin' or private.has_admin_permission('rooms_manage') or owner_id=(select auth.uid()))
with check (private.get_current_role()<>'admin' or private.has_admin_permission('rooms_manage') or owner_id=(select auth.uid()));
drop policy if exists admin_permission_rooms_delete on public.rooms;
create policy admin_permission_rooms_delete on public.rooms as restrictive for delete to authenticated
using (private.get_current_role()<>'admin' or private.has_admin_permission('rooms_manage') or owner_id=(select auth.uid()));

create or replace function private.current_user_can_manage_agency_membership(p_agency uuid)
returns boolean language sql stable security definer
set search_path='pg_catalog','public','private'
as $$
  select private.agency_can_manage_membership(p_agency,auth.uid());
$$;
revoke all on function private.current_user_can_manage_agency_membership(uuid) from public,anon;
grant execute on function private.current_user_can_manage_agency_membership(uuid) to authenticated;

drop policy if exists agency_exit_read_related on public.agency_exit_requests;
create policy agency_exit_read_related on public.agency_exit_requests
for select to authenticated using (
  host_id=(select auth.uid())
  or private.current_user_can_manage_agency_membership(agency_id)
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_memberships_read_related on public.agency_memberships;
create policy agency_memberships_read_related on public.agency_memberships
for select to authenticated using (
  host_id=(select auth.uid())
  or private.current_user_can_manage_agency_membership(agency_id)
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_team_roles_read_related on public.agency_team_roles;
create policy agency_team_roles_read_related on public.agency_team_roles
for select to authenticated using (
  user_id=(select auth.uid())
  or private.current_user_can_manage_agency_membership(agency_id)
  or (select private.has_admin_permission('agencies_manage'))
);
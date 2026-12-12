-- Allow active assistants to view membership rows for their agency.
-- The SECURITY DEFINER decision RPC still enforces who may approve or reject.
drop policy if exists agency_memberships_read_related on public.agency_memberships;

create policy agency_memberships_read_related
on public.agency_memberships
for select
to authenticated
using (
  host_id = auth.uid()
  or exists (
    select 1
    from public.agencies a
    where a.id = agency_memberships.agency_id
      and a.owner_id = auth.uid()
  )
  or exists (
    select 1
    from public.agency_team_roles r
    where r.agency_id = agency_memberships.agency_id
      and r.user_id = auth.uid()
      and r.role = 'assistant'
      and r.is_active = true
  )
  or private.has_admin_permission('agencies_manage')
);

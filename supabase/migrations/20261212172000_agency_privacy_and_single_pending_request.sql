-- Tighten agency privacy and prevent hosts opening parallel join requests.
create unique index if not exists agency_memberships_one_pending_request_per_host
  on public.agency_memberships(host_id) where status='pending';

revoke select on public.agencies from authenticated;
grant select(id,owner_id,name,status,created_at) on public.agencies to authenticated;

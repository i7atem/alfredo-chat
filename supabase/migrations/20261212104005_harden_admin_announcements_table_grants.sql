revoke all on table public.admin_announcements from public, anon, authenticated, service_role;
grant select, insert, update, delete on table public.admin_announcements to authenticated;

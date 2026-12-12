create index if not exists user_admin_permissions_permission_key_idx on private.user_admin_permissions(permission_key);
drop policy if exists admin_permission_payment_requests_select on public.coin_payment_requests;
create policy admin_permission_payment_requests_select on public.coin_payment_requests as restrictive for select to authenticated
using ((user_id=(select auth.uid())) or private.get_current_role()<>'admin' or private.has_admin_permission('payments_review'));
drop policy if exists admin_permission_restrictions_select on public.user_restrictions;
create policy admin_permission_restrictions_select on public.user_restrictions as restrictive for select to authenticated
using (private.get_current_role()<>'admin' or private.has_admin_permission('members_manage') or user_id=(select auth.uid()));
drop policy if exists user_admin_permissions_self_or_owner_read on private.user_admin_permissions;
create policy user_admin_permissions_self_or_owner_read on private.user_admin_permissions for select to authenticated
using (user_id=(select auth.uid()) or private.get_current_role()='super_admin');

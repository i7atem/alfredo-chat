drop policy if exists agency_ad_reports_admin_read on public.agency_ad_reports;
create policy agency_ad_reports_admin_read on public.agency_ad_reports
for select to authenticated using (
  reporter_id=(select auth.uid()) or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_ads_public_active_read on public.agency_ads;
create policy agency_ads_public_active_read on public.agency_ads
for select to authenticated using (
  (status='published' and expires_at>now())
  or advertiser_id=(select auth.uid())
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_exit_read_related on public.agency_exit_requests;
create policy agency_exit_read_related on public.agency_exit_requests
for select to authenticated using (
  host_id=(select auth.uid())
  or private.agency_can_manage_membership(agency_id,(select auth.uid()))
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_gift_earnings_read_own_or_agent on public.agency_gift_earnings;
create policy agency_gift_earnings_read_own_or_agent on public.agency_gift_earnings
for select to authenticated using (
  host_id=(select auth.uid())
  or exists(select 1 from public.agencies a where a.id=agency_gift_earnings.agency_id and a.owner_id=(select auth.uid()))
);

drop policy if exists agency_memberships_read_related on public.agency_memberships;
create policy agency_memberships_read_related on public.agency_memberships
for select to authenticated using (
  host_id=(select auth.uid())
  or private.agency_can_manage_membership(agency_id,(select auth.uid()))
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_invites_read_related on public.agency_team_invitations;
create policy agency_invites_read_related on public.agency_team_invitations
for select to authenticated using (
  target_user_id=(select auth.uid())
  or invited_by=(select auth.uid())
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists agency_team_roles_read_related on public.agency_team_roles;
create policy agency_team_roles_read_related on public.agency_team_roles
for select to authenticated using (
  user_id=(select auth.uid())
  or private.agency_can_manage_membership(agency_id,(select auth.uid()))
  or (select private.has_admin_permission('agencies_manage'))
);

drop policy if exists room_mic_locks_read_room_members on public.room_mic_locks;
create policy room_mic_locks_read_room_members on public.room_mic_locks
for select to authenticated using (
  exists(select 1 from public.room_members rm where rm.room_id=room_mic_locks.room_id and rm.user_id=(select auth.uid()))
  or exists(select 1 from public.rooms r where r.id=room_mic_locks.room_id and r.owner_id=(select auth.uid()))
);
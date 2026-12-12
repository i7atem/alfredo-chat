create unique index if not exists agency_team_invites_one_pending_per_user
on public.agency_team_invitations(agency_id,target_user_id)
where status='pending';
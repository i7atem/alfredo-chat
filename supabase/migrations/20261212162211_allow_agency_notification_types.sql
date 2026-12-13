alter table public.notifications drop constraint if exists notifications_notification_type_check;
alter table public.notifications add constraint notifications_notification_type_check
check (notification_type = any(array[
  'message'::text,'gift'::text,'follow'::text,'system'::text,'moderation'::text,
  'agency_membership_request'::text,'agency_membership_result'::text,
  'agency_exit_request'::text,'agency_exit_result'::text,
  'agency_membership_cancelled'::text,'agency_exit_cancelled'::text,
  'agency_team_invitation'::text,'agency_team_invitation_result'::text,
  'agency_team_rank_changed'::text
]));
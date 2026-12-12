# Alfredo Chat Admin Control Center

## Privilege model
- `super_admin` is the system-owner role. It can appoint administrators, change member public IDs, edit member display names, grant or adjust wallet credit, grant VIP, manage restrictions, rooms, catalogues, payment methods, and application settings. Other administrators receive only the granular capabilities enabled by the system owner.
- `admin` can perform operational moderation and room/catalogue management where the existing policies allow it.
- `support` remains a support role and does not receive owner-only financial or identity controls.
- The system-owner role cannot be reassigned through the member-role control.

## Public identifiers
- Member-facing IDs are the eight-digit `profiles.user_code`; the audited admin RPC checks format and uniqueness.
- Rooms now have a separate human-readable `rooms.room_code` (for example `R-05CE8902`). It can be changed by an administrator and is shown in room cards and invitations.
- Internal UUID primary keys are deliberately immutable through the panel. They are foreign-key anchors used by messages, room membership, games, wallet and other records. Changing a UUID in place would break those relationships; use the public codes for identity changes.

## Auditing
- `public.admin_audit_logs` stores actor, action, entity, reason, before/after JSON and timestamp.
- Member ID/name, room edits/deletions, app settings, role changes, bans/unbans, wallet adjustments, gift/catalogue/payment-method edits and report status changes are audited.
- Admin audit entries are read-only from the client. Writes happen through protected database functions or database triggers. Coin top-up approvals/rejections record the reviewer, request snapshot, result and wallet balance delta.

## Application controls
- `maintenance_mode` is enforced at app entry for ordinary users; `super_admin` retains access to the panel to turn it off.
- `public_announcements` is shown on the maintenance screen when maintenance mode is enabled.
- `minimum_version` is stored as an admin-managed setting; a client version gate still needs to be wired before this setting can block outdated app builds.

## Safety
- Admin changes require a reason for sensitive operations.
- Payment approvals continue to use the existing reviewed top-up workflow.
- Room deletion is explicit, reason-required and audited; related records follow the existing foreign-key cascade/set-null rules.
## Administrative announcements
- Admins can create, edit, publish, pause and delete announcements from the admin panel.
- Published announcements appear as a banner on the home screen for authenticated users; tapping the banner opens the full message.
- Each announcement has a title, body and priority (info, important or urgent). Drafts and unpublished announcements are visible only to admins.
- Announcement visibility can be bounded by optional start/end timestamps in the database; the current panel publishes immediately and leaves an end date unset.
- RLS limits management to admin and super_admin; members can read only currently active published announcements. Create, update, publish/unpublish and delete actions are written to the admin audit log.

## Granular administrator permissions
- The system owner can configure each administrator independently from the permission matrix in the admin panel.
- Permission groups: member management, room management, report moderation, gift catalog, store catalog, payment review, administrative announcements, global app settings, audit log viewing, and staff-role management.
- A new administrator starts with the existing administrator capability set for backward compatibility. The owner can revoke individual capabilities; restoring a capability removes its override.
- Permission overrides are stored in the private schema and cannot be edited directly by clients. Read access is limited by RLS to the current administrator or the system owner. Changes go through a super-admin-only RPC, require a reason, and are written to the audit log.
- Restrictive RLS policies enforce the applicable permissions for room, report, gift, store, payment-method, announcement, app-setting, audit, and restriction data. Protected RPCs enforce member, room, app-setting, payment-review, and staff-role permissions.
- Wallet adjustments, VIP activation, member display-name edits, and appointment of administrators remain system-owner-only operations. The system owner cannot change their own permission set through the matrix.

## Community content moderation
- A dedicated `content_manage` permission controls post and comment moderation.
- Authorized administrators can hide or restore posts and comments, pin/unpin posts, and permanently delete content.
- Every action requires a reason and creates an admin audit event with before/after state where applicable.
- Hidden content is excluded from member feeds and comment lists. Authors can still see their own hidden content; authorized moderators can inspect all content.
- The moderation RPC is implemented in the private schema behind a SECURITY INVOKER public wrapper; direct table deletion is restricted by RLS.

- Newly appointed administrators start with community content moderation disabled; the system owner must explicitly grant `content_manage`.
- Moderation actor foreign keys are indexed for scalable audit operations.

## Room staff management and audit
- Room owners can appoint or remove assistants and moderators from the room member manager. Assistants can promote regular members to moderators, but cannot appoint assistants or change existing staff roles.
- Moderators can manage regular members and control microphone lock; assistants can manage members and room settings. Neither role can moderate the owner or another staff member.
- Room role changes, member joins/leaves, moderation mute changes, microphone seat changes, chat permission changes, and room bans are captured in `room_staff_audit_logs` with actor, target, timestamp, and before/after snapshots where applicable.
- Room owners and assistants can view the combined activity and moderation history from the room activity log. Audit rows cannot be inserted or changed directly by authenticated clients; database triggers create them.

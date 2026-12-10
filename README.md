# ALFREDO CHAT

Flutter social voice-room and messaging application for Android and iOS.

## Implemented application foundation

- Phone registration with country selector, country-code validation, date of birth, password, and 8-digit member code.
- Google, Facebook, and Apple OAuth entry points. Google is configured; Facebook and Apple still require provider credentials.
- Supabase-backed member profiles and a safe public member directory.
- One automatically provisioned room per member (backfilled for existing accounts), 1–30 microphone seats, independent room cover, free background presets, optional hashed access-code lock, followers, follower-only room chat, favorites, room activity history, supporter leaderboard, challenges, announcements, and owner moderation.
- Direct conversations, real-time message stream, community posts, likes, reports, notifications, and moderation queue.
- Role-based administration: system owner, admins, support staff, and members, including member-role changes, room controls, report review, gift catalog, wallet adjustments, and account bans.
- Supabase Storage buckets and ownership policies for avatars, covers, posts, room covers, and private chat media.
- User notifications for new direct messages and gifts.
- Wallet ledger, gift catalogue, and secure gift transfer RPC.
- Arabic RTL and English LTR interface with dark purple and gold styling, persisted light/dark/system theme, editable profile avatar, private-profile visibility, VIP levels and support levels.

## Backend

The initial auth migration is committed under `supabase/migrations`. The active Supabase project also has the subsequent feature migrations recorded in its migration history. The app uses the public client key only. Row Level Security protects user data, conversations, room membership, posts, reports, wallets, and storage objects.

The LiveKit token Edge Function is stored in `supabase/functions/livekit-token/index.ts` and deployed as `livekit-token`. It validates the user's Supabase session and room membership before issuing a short-lived LiveKit token. The LiveKit API secret must remain server-side.

### Required LiveKit Edge Function secrets

In Supabase Dashboard → Edge Functions → Secrets, configure:

- `LIVEKIT_URL`: your LiveKit server URL, beginning with `wss://`.
- `LIVEKIT_API_KEY`: your LiveKit API key.
- `LIVEKIT_API_SECRET`: your LiveKit API secret.

Without these three values, room browsing, seat management and room chat still work, but live audio cannot connect. Push-to-talk is enabled while the member's mic is muted; the mic must be assigned to the member. Never put the LiveKit API secret in Flutter, GitHub source, or a public client.

### Authentication providers

- Phone sign-up currently follows the agreed temporary no-SMS-confirmation setup. Configure a real SMS provider and phone verification before public production launch.
- Google OAuth is configured for the existing project.
- Facebook and Apple require their own developer credentials and provider setup in Supabase.
- Keep the configured Android redirect URI aligned with `lib/services/auth_service.dart`.

### Payments

The wallet ledger and gift transfer logic are present. VIP charge points are credited only from verified `top_up_confirmed` wallet transactions. The $4.99 monthly VIP subscription screen is present, but checkout/renewal is not enabled until a payment provider and merchant account are configured. Never credit customer balances based only on a client-side request. Do not credit customer balances based only on a client-side request.

## Build an APK

The repository's GitHub Actions workflow builds a release APK on pushes to `main`. It requires the GitHub Actions secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY`. The service-role key must never be added to the app or the workflow.

When a build completes successfully, open its workflow run and download the `alfredo-chat-android` artifact. A successful build confirms compilation, not that external services or every runtime flow have been tested.

## Production readiness

Before public release, configure LiveKit secrets, Facebook/Apple provider credentials if required, SMS verification, and a real payment provider. Then test registration, two-user messaging, room audio between multiple devices, room permissions, admin controls, and wallet transactions end to end.


## Room and membership progression

- A room is created automatically after each profile is created. Its initial name is the member's 8-digit code and its initial cover copies the profile avatar once; later avatar changes do not alter the room cover.
- Room followers may send room chat messages. Non-followers can join and use available microphone seats, but cannot send room messages.
- Room access codes are stored as password hashes. Owners can replace or remove the code at any time.
- Support levels run from 1 to 100 and increase by 2,500 diamonds of gifts sent per level. The support level is exposed in the public member directory; support points are not.
- VIP levels run from 1 to 10 and increase by 10,000 verified top-up points per level. VIP points are returned only by the authenticated member's own progress RPC. The monthly subscription is $4.99; payment activation is pending provider configuration.

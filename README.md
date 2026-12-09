# ALFREDO CHAT

Flutter social messaging app for Android and iOS.

## Current foundation

- Arabic right-to-left sign-in and registration UI.
- Email and phone/password authentication through Supabase Auth.
- OAuth entry points for Google, Facebook, and Apple.
- First authenticated home screen.
- GitHub Actions workflow to build an Android release APK and store it as a workflow artifact.

## Supabase setup

Pass the project URL and anon/publishable key at build time:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Never commit a Supabase service-role key or private provider secrets.

In Supabase Dashboard:

1. Enable Email and Phone providers under Authentication > Providers.
2. Configure an SMS provider before testing phone authentication.
3. Configure Google, Facebook, and Apple provider credentials before using their buttons.
4. Add the OAuth redirect URL configured in `lib/services/auth_service.dart` to Supabase Authentication URL settings and the Android app's deep-link configuration.

## Build an APK

Every push to `main` starts the Android APK workflow. You can also start it manually from the repository's Actions tab. When it finishes, open the workflow run and download the `alfredo-chat-android` artifact.

The APK workflow artifact is for testing. It is not a Play Store release.

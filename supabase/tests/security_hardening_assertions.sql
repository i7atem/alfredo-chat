-- Run against the Alfredo Chat Supabase project after applying migrations.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_tables
    WHERE schemaname = 'public' AND rowsecurity = false
  ) THEN
    RAISE EXCEPTION 'Security check failed: a public table has RLS disabled';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies p
    JOIN pg_class c ON c.relname = p.tablename
    JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = p.schemaname
    JOIN pg_policy pol ON pol.polrelid = c.oid AND pol.polname = p.policyname
    WHERE p.schemaname = 'public'
      AND (
        p.policyname = 'Active accounts only'
        OR p.policyname LIKE 'admin_permission_%'
        OR p.policyname IN (
          'community_comments_delete_guard',
          'community_comments_visibility_guard',
          'community_posts_delete_guard',
          'community_posts_visibility_guard'
        )
      )
      AND pol.polpermissive
  ) THEN
    RAISE EXCEPTION 'Security check failed: a guard policy is still permissive';
  END IF;

  IF has_table_privilege('authenticated', 'public.messages', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.conversation_members', 'UPDATE') THEN
    RAISE EXCEPTION 'Security check failed: direct chat row updates are still granted';
  END IF;


  IF EXISTS (
    SELECT 1 FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND grantee = 'anon'
      AND privilege_type IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE')
  ) THEN
    RAISE EXCEPTION 'Security check failed: anon has direct data access to public tables';
  END IF;


  IF EXISTS (
    SELECT 1 FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND grantee IN ('anon', 'authenticated')
      AND privilege_type IN ('TRUNCATE', 'REFERENCES', 'TRIGGER')
  ) THEN
    RAISE EXCEPTION 'Security check failed: API roles retain unnecessary table privileges';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.wallet_transactions'::regclass
      AND tgname = 'wallet_transactions_active_user_guard'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Security check failed: restricted-account economy guard is missing';
  END IF;
END
$$;
-- This assertion set is part of the release gate for the updated Android APK.

-- Tighten legacy permissive policies without removing their intended access rules.
-- "Active accounts only" is a guard and must be RESTRICTIVE, not an access grant.
-- Admin permission and community visibility guards must constrain the base policies.
DO $$
DECLARE
  p record;
  v_sql text;
BEGIN
  FOR p IN
    SELECT schemaname, tablename, policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        policyname = 'Active accounts only'
        OR policyname LIKE 'admin_permission_%'
        OR policyname IN (
          'community_comments_delete_guard',
          'community_comments_visibility_guard',
          'community_posts_delete_guard',
          'community_posts_visibility_guard'
        )
      )
  LOOP
    EXECUTE format('DROP POLICY %I ON %I.%I', p.policyname, p.schemaname, p.tablename);

    v_sql := format(
      'CREATE POLICY %I ON %I.%I AS RESTRICTIVE FOR %s TO %s',
      p.policyname,
      p.schemaname,
      p.tablename,
      p.cmd,
      array_to_string(p.roles, ', ')
    );

    IF p.qual IS NOT NULL THEN
      v_sql := v_sql || format(' USING (%s)', p.qual);
    END IF;

    IF p.with_check IS NOT NULL THEN
      v_sql := v_sql || format(' WITH CHECK (%s)', p.with_check);
    END IF;

    EXECUTE v_sql;
  END LOOP;
END
$$;
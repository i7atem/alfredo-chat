-- Keep the existing public RPC endpoints while ensuring their wrappers do not run
-- with elevated privileges. The underlying private SECURITY DEFINER functions
-- retain the authorization checks and elevated access they require.

GRANT EXECUTE ON FUNCTION private.join_room_with_code(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.request_agency_membership(uuid) TO authenticated;

ALTER FUNCTION public.create_direct_conversation(uuid) SECURITY INVOKER;
ALTER FUNCTION public.join_room_with_code(uuid, text) SECURITY INVOKER;
ALTER FUNCTION public.request_agency_membership(uuid) SECURITY INVOKER;

-- Release validation: rebuild the APK after the security wrapper migration.

-- Direct client updates to conversation membership and chat messages are not used by the current app.
-- Keep membership and message mutations on validated server-side flows only.
REVOKE UPDATE ON TABLE public.conversation_members FROM authenticated;
REVOKE UPDATE ON TABLE public.messages FROM authenticated;
-- Prevent restricted accounts from performing user-initiated economy transactions.
-- This trigger also protects SECURITY DEFINER purchase/gift RPCs, which bypass table RLS.
CREATE OR REPLACE FUNCTION private.prevent_banned_user_economy_transaction()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, private
AS $$
BEGIN
  IF NEW.transaction_type IN ('gift_sent', 'store_purchase')
     AND NEW.user_id = auth.uid()
     AND private.is_user_banned(auth.uid()) THEN
    RAISE EXCEPTION 'Account restricted';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS wallet_transactions_active_user_guard ON public.wallet_transactions;
CREATE TRIGGER wallet_transactions_active_user_guard
BEFORE INSERT ON public.wallet_transactions
FOR EACH ROW
EXECUTE FUNCTION private.prevent_banned_user_economy_transaction();
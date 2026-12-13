CREATE OR REPLACE FUNCTION private.prevent_banned_user_economy_transaction()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, private
AS $$
BEGIN
  IF NEW.transaction_type IN ('gift_sent', 'store_purchase', 'agency_ad_publish')
     AND NEW.user_id = auth.uid()
     AND private.is_user_banned(auth.uid()) THEN
    RAISE EXCEPTION 'Account restricted';
  END IF;
  RETURN NEW;
END;
$$;
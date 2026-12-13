drop policy if exists coin_proofs_owner_delete_pending on storage.objects;
create policy coin_proofs_owner_delete_orphan on storage.objects for delete to authenticated
using(bucket_id='coin-payment-proofs' and (storage.foldername(name))[1]=(select auth.uid())::text and not exists(select 1 from public.coin_payment_requests r where r.proof_path=storage.objects.name));

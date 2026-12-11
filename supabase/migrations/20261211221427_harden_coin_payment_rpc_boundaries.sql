create or replace function private.submit_coin_payment_request(p_package_id uuid,p_payment_method_id uuid,p_proof_path text,p_transfer_reference text default '')
returns uuid language plpgsql security definer set search_path=pg_catalog,public,private,storage
as $function$
declare buyer uuid:=auth.uid(); pkg public.coin_packages%rowtype; method public.coin_payment_methods%rowtype; request_id uuid;
begin
 if buyer is null then raise exception 'Authentication required'; end if;
 if p_proof_path is null or split_part(p_proof_path,'/',1)<>buyer::text then raise exception 'Invalid proof path'; end if;
 select * into pkg from public.coin_packages where id=p_package_id and is_active=true;
 if not found then raise exception 'Coin package is unavailable'; end if;
 select * into method from public.coin_payment_methods where id=p_payment_method_id and is_active=true;
 if not found then raise exception 'Payment method is unavailable'; end if;
 if not exists(select 1 from storage.objects where bucket_id='coin-payment-proofs' and name=p_proof_path) then raise exception 'Payment proof file was not uploaded'; end if;
 insert into public.coin_payment_requests(user_id,package_id,payment_method_id,package_code,price_usd,coin_amount,proof_path,transfer_reference)
 values(buyer,pkg.id,method.id,pkg.package_code,pkg.price_usd,pkg.coin_amount,p_proof_path,coalesce(left(p_transfer_reference,160),'')) returning id into request_id;
 return request_id;
end; $function$;
create or replace function private.review_coin_payment_request(p_request_id uuid,p_approve boolean,p_review_note text default '')
returns void language plpgsql security definer set search_path=pg_catalog,public,private
as $function$
declare actor uuid:=auth.uid(); req public.coin_payment_requests%rowtype;
begin
 if actor is null or not private.has_any_role(array['admin','super_admin']::text[]) then raise exception 'Admin permission required'; end if;
 select * into req from public.coin_payment_requests where id=p_request_id for update;
 if not found then raise exception 'Payment request not found'; end if;
 if req.status<>'pending' then raise exception 'Payment request already reviewed'; end if;
 if p_approve then
  insert into public.wallet_accounts(user_id,balance) values(req.user_id,0) on conflict(user_id) do nothing;
  update public.wallet_accounts set balance=balance+req.coin_amount,updated_at=now() where user_id=req.user_id;
  insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description)
  values(req.user_id,req.coin_amount,'topup',req.id,'Approved coin package: '||req.package_code);
  update public.coin_payment_requests set status='approved',review_note=left(coalesce(p_review_note,''),500),reviewed_by=actor,reviewed_at=now() where id=req.id;
 else
  if length(trim(coalesce(p_review_note,'')))<3 then raise exception 'A rejection reason is required'; end if;
  update public.coin_payment_requests set status='rejected',review_note=left(trim(p_review_note),500),reviewed_by=actor,reviewed_at=now() where id=req.id;
 end if;
end; $function$;
create or replace function public.submit_coin_payment_request(p_package_id uuid,p_payment_method_id uuid,p_proof_path text,p_transfer_reference text default '')
returns uuid language sql set search_path=pg_catalog,private as $function$ select private.submit_coin_payment_request(p_package_id,p_payment_method_id,p_proof_path,p_transfer_reference); $function$;
create or replace function public.review_coin_payment_request(p_request_id uuid,p_approve boolean,p_review_note text default '')
returns void language sql set search_path=pg_catalog,private as $function$ select private.review_coin_payment_request(p_request_id,p_approve,p_review_note); $function$;
revoke all on function public.submit_coin_payment_request(uuid,uuid,text,text) from public,anon;
revoke all on function public.review_coin_payment_request(uuid,boolean,text) from public,anon;
grant usage on schema private to authenticated;
grant execute on function private.submit_coin_payment_request(uuid,uuid,text,text) to authenticated;
grant execute on function private.review_coin_payment_request(uuid,boolean,text) to authenticated;
grant execute on function public.submit_coin_payment_request(uuid,uuid,text,text) to authenticated;
grant execute on function public.review_coin_payment_request(uuid,boolean,text) to authenticated;
update storage.buckets set allowed_mime_types=array['image/jpeg','image/png','image/webp'] where id='coin-payment-proofs';

create or replace function private.review_coin_payment_request(p_request_id uuid,p_approve boolean,p_review_note text default '')
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare actor uuid:=auth.uid(); req public.coin_payment_requests%rowtype; old_balance bigint; new_balance bigint;
begin
 if actor is null or not private.has_any_role(array['admin','super_admin']::text[]) then raise exception 'Admin permission required'; end if;
 select * into req from public.coin_payment_requests where id=p_request_id for update;
 if not found then raise exception 'Payment request not found'; end if;
 if req.status<>'pending' then raise exception 'Payment request already reviewed'; end if;
 if p_approve then
  insert into public.wallet_accounts(user_id,balance) values(req.user_id,0) on conflict(user_id) do nothing;
  select balance into old_balance from public.wallet_accounts where user_id=req.user_id for update;
  update public.wallet_accounts set balance=balance+req.coin_amount,updated_at=now() where user_id=req.user_id returning balance into new_balance;
  insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description)
  values(req.user_id,req.coin_amount,'topup',req.id,'Approved coin package: '||req.package_code);
  update public.coin_payment_requests set status='approved',review_note=left(coalesce(p_review_note,''),500),reviewed_by=actor,reviewed_at=now() where id=req.id;
  perform private.record_admin_audit('coin_payment_approved','coin_payment_request',req.id::text,coalesce(nullif(trim(p_review_note),''),'Payment proof approved'),
   jsonb_build_object('status','pending','user_id',req.user_id,'package_code',req.package_code,'coin_amount',req.coin_amount),
   jsonb_build_object('status','approved','review_note',left(coalesce(p_review_note,''),500),'wallet_balance_before',old_balance,'wallet_balance_after',new_balance),
   '{"source":"admin_panel","wallet_credit_once":true}'::jsonb);
 else
  if length(trim(coalesce(p_review_note,'')))<3 then raise exception 'A rejection reason is required'; end if;
  update public.coin_payment_requests set status='rejected',review_note=left(trim(p_review_note),500),reviewed_by=actor,reviewed_at=now() where id=req.id;
  perform private.record_admin_audit('coin_payment_rejected','coin_payment_request',req.id::text,trim(p_review_note),
   jsonb_build_object('status','pending','user_id',req.user_id,'package_code',req.package_code,'coin_amount',req.coin_amount),
   jsonb_build_object('status','rejected','review_note',left(trim(p_review_note),500)),
   '{"source":"admin_panel","wallet_credit_once":false}'::jsonb);
 end if;
end $$;
revoke all on function private.review_coin_payment_request(uuid,boolean,text) from public,anon;
grant execute on function private.review_coin_payment_request(uuid,boolean,text) to authenticated;
revoke all on function public.review_coin_payment_request(uuid,boolean,text) from public,anon;
grant execute on function public.review_coin_payment_request(uuid,boolean,text) to authenticated;

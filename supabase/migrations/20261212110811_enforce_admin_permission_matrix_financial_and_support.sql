create or replace function public.get_my_admin_permissions() returns jsonb language plpgsql stable security invoker set search_path='pg_catalog','private','public' as $$
declare v_role text;
begin
 v_role:=private.get_current_role();
 if v_role='support' then return '{}'::jsonb; end if;
 if v_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 return coalesce((select jsonb_object_agg(c.permission_key,case when v_role='super_admin' then true else coalesce(p.allowed,true) end)
 from private.admin_permission_catalog c left join private.user_admin_permissions p on p.permission_key=c.permission_key and p.user_id=auth.uid()),'{}'::jsonb);
end; $$;
create or replace function private.review_coin_payment_request(p_request_id uuid,p_approve boolean,p_review_note text default '') returns void
language plpgsql security definer set search_path='pg_catalog','public','private' as $$
declare actor uuid:=auth.uid(); req public.coin_payment_requests%rowtype; old_balance bigint; new_balance bigint;
begin
 if actor is null or not private.has_admin_permission('payments_review') then raise exception 'Admin permission required'; end if;
 select * into req from public.coin_payment_requests where id=p_request_id for update;
 if not found then raise exception 'Payment request not found'; end if;
 if req.status<>'pending' then raise exception 'Payment request already reviewed'; end if;
 if p_approve then
  insert into public.wallet_accounts(user_id,balance) values(req.user_id,0) on conflict(user_id) do nothing;
  select balance into old_balance from public.wallet_accounts where user_id=req.user_id for update;
  update public.wallet_accounts set balance=balance+req.coin_amount,updated_at=now() where user_id=req.user_id returning balance into new_balance;
  insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description) values(req.user_id,req.coin_amount,'topup',req.id,'Approved coin package: '||req.package_code);
  update public.coin_payment_requests set status='approved',review_note=left(coalesce(p_review_note,''),500),reviewed_by=actor,reviewed_at=now() where id=req.id;
  perform private.record_admin_audit('coin_payment_approved','coin_payment_request',req.id::text,coalesce(nullif(trim(p_review_note),''),'Payment proof approved'),jsonb_build_object('status','pending','user_id',req.user_id,'package_code',req.package_code,'coin_amount',req.coin_amount),jsonb_build_object('status','approved','review_note',left(coalesce(p_review_note,''),500),'wallet_balance_before',old_balance,'wallet_balance_after',new_balance),jsonb_build_object('source','admin_panel','wallet_credit_once',true));
 else
  if length(trim(coalesce(p_review_note,'')))<3 then raise exception 'A rejection reason is required'; end if;
  update public.coin_payment_requests set status='rejected',review_note=left(trim(p_review_note),500),reviewed_by=actor,reviewed_at=now() where id=req.id;
  perform private.record_admin_audit('coin_payment_rejected','coin_payment_request',req.id::text,trim(p_review_note),jsonb_build_object('status','pending','user_id',req.user_id,'package_code',req.package_code,'coin_amount',req.coin_amount),jsonb_build_object('status','rejected','review_note',left(trim(p_review_note),500)),jsonb_build_object('source','admin_panel','wallet_credit_once',false));
 end if;
end; $$;
revoke all on function private.review_coin_payment_request(uuid,boolean,text) from public,anon;
grant execute on function private.review_coin_payment_request(uuid,boolean,text) to authenticated;
create policy admin_permission_payment_requests_select on public.coin_payment_requests as restrictive for select to authenticated using (user_id=auth.uid() or private.get_current_role()<>'admin' or private.has_admin_permission('payments_review'));
create policy admin_permission_payment_requests_update on public.coin_payment_requests as restrictive for update to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('payments_review')) with check (private.get_current_role()<>'admin' or private.has_admin_permission('payments_review'));
create policy admin_permission_announcements_select on public.admin_announcements as restrictive for select to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('announcements_manage') or (is_published and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now())));
create policy admin_permission_settings_select on public.app_settings as restrictive for select to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('app_settings_manage') or key=any(array['maintenance_mode','minimum_version','public_announcements']));
create policy admin_permission_payment_methods_select on public.coin_payment_methods as restrictive for select to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('payments_review') or is_active);
create policy admin_permission_gifts_select on public.gifts as restrictive for select to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('gifts_manage') or is_active);
create policy admin_permission_store_select on public.store_items as restrictive for select to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('store_manage') or is_active);
create policy admin_permission_restrictions_select on public.user_restrictions as restrictive for select to authenticated using (private.get_current_role()<>'admin' or private.has_admin_permission('members_manage') or user_id=auth.uid());

create table if not exists public.coin_packages (
 id uuid primary key default gen_random_uuid(), package_code text not null unique,
 price_usd numeric(8,2) not null check(price_usd>0), coin_amount bigint not null check(coin_amount>0),
 sort_order integer not null default 0, is_active boolean not null default true, created_at timestamptz not null default now()
);
insert into public.coin_packages(package_code,price_usd,coin_amount,sort_order,is_active) values
('starter_9k',0.99,9000,10,true),('basic_30k',2.99,30000,20,true),('plus_52k',4.99,52000,30,true),
('popular_100k',9.99,100000,40,true),('pro_220k',19.99,220000,50,true),('elite_600k',49.99,600000,60,true),
('legend_1300k',99.99,1300000,70,true)
on conflict(package_code) do update set price_usd=excluded.price_usd,coin_amount=excluded.coin_amount,sort_order=excluded.sort_order;

create table if not exists public.coin_payment_methods (
 id uuid primary key default gen_random_uuid(), method_name text not null, instructions text not null default '',
 account_label text not null default '', account_value text not null default '',
 is_active boolean not null default false, sort_order integer not null default 0,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.coin_payment_requests (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 package_id uuid not null references public.coin_packages(id) on delete restrict,
 payment_method_id uuid not null references public.coin_payment_methods(id) on delete restrict,
 package_code text not null, price_usd numeric(8,2) not null check(price_usd>0), coin_amount bigint not null check(coin_amount>0),
 proof_path text not null unique, transfer_reference text not null default '',
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 review_note text not null default '', reviewed_by uuid references auth.users(id), reviewed_at timestamptz,
 created_at timestamptz not null default now()
);
create index if not exists coin_payment_requests_user_created_idx on public.coin_payment_requests(user_id,created_at desc);
create index if not exists coin_payment_requests_status_created_idx on public.coin_payment_requests(status,created_at desc);
alter table public.coin_packages enable row level security;
alter table public.coin_payment_methods enable row level security;
alter table public.coin_payment_requests enable row level security;
create policy coin_packages_active_read on public.coin_packages for select to authenticated using(is_active=true);
create policy coin_packages_admin_manage on public.coin_packages for all to authenticated
 using((select private.has_any_role(array['admin','super_admin']::text[])))
 with check((select private.has_any_role(array['admin','super_admin']::text[])));
create policy coin_payment_methods_active_read on public.coin_payment_methods for select to authenticated using(is_active=true);
create policy coin_payment_methods_admin_manage on public.coin_payment_methods for all to authenticated
 using((select private.has_any_role(array['admin','super_admin']::text[])))
 with check((select private.has_any_role(array['admin','super_admin']::text[])));
create policy coin_payment_requests_owner_read on public.coin_payment_requests for select to authenticated using(user_id=(select auth.uid()));
create policy coin_payment_requests_admin_read on public.coin_payment_requests for select to authenticated
 using((select private.has_any_role(array['admin','super_admin']::text[])));
grant select on public.coin_packages,public.coin_payment_methods,public.coin_payment_requests to authenticated;
grant insert,update,delete on public.coin_payment_methods,public.coin_packages to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('coin-payment-proofs','coin-payment-proofs',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
create policy coin_proofs_owner_upload on storage.objects for insert to authenticated
with check(bucket_id='coin-payment-proofs' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy coin_proofs_owner_or_admin_read on storage.objects for select to authenticated
using(bucket_id='coin-payment-proofs' and ((storage.foldername(name))[1]=(select auth.uid())::text or (select private.has_any_role(array['admin','super_admin']::text[]))));
create policy coin_proofs_owner_delete_pending on storage.objects for delete to authenticated
using(bucket_id='coin-payment-proofs' and (storage.foldername(name))[1]=(select auth.uid())::text);

create or replace function public.submit_coin_payment_request(p_package_id uuid,p_payment_method_id uuid,p_proof_path text,p_transfer_reference text default '')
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
revoke all on function public.submit_coin_payment_request(uuid,uuid,text,text) from public,anon;
grant execute on function public.submit_coin_payment_request(uuid,uuid,text,text) to authenticated;

create or replace function public.review_coin_payment_request(p_request_id uuid,p_approve boolean,p_review_note text default '')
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
revoke all on function public.review_coin_payment_request(uuid,boolean,text) from public,anon;
grant execute on function public.review_coin_payment_request(uuid,boolean,text) to authenticated;

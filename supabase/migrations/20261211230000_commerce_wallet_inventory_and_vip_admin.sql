-- Alfredo Chat commerce layer. All additions are isolated from existing wallet/gift functions.
create table if not exists public.store_items (
  id uuid primary key default gen_random_uuid(),
  item_code text not null unique,
  category text not null check (category in ('profile_frame','room_background','mic_frame','post_background')),
  name text not null,
  asset_key text not null,
  coin_price bigint check (coin_price is null or coin_price > 0),
  is_active boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_inventory (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  item_id uuid not null references public.store_items(id) on delete restrict,
  source text not null default 'purchase' check (source in ('purchase','admin_grant')),
  acquired_at timestamptz not null default now(),
  unique(user_id,item_id)
);

create index if not exists store_items_active_sort_idx
  on public.store_items(is_active,sort_order);
create index if not exists user_inventory_user_idx
  on public.user_inventory(user_id,acquired_at desc);

alter table public.store_items enable row level security;
alter table public.user_inventory enable row level security;

grant select,insert,update,delete on public.store_items to authenticated;
grant select on public.user_inventory to authenticated;

drop policy if exists store_items_active_read on public.store_items;
create policy store_items_active_read on public.store_items
  for select to authenticated
  using (is_active or private.has_any_role(array['admin','super_admin']));

drop policy if exists store_items_admin_manage on public.store_items;
create policy store_items_admin_manage on public.store_items
  for all to authenticated
  using (private.has_any_role(array['admin','super_admin']))
  with check (private.has_any_role(array['admin','super_admin']));

drop policy if exists user_inventory_owner_read on public.user_inventory;
create policy user_inventory_owner_read on public.user_inventory
  for select to authenticated
  using (user_id = auth.uid() or private.has_any_role(array['admin','super_admin']));

insert into public.store_items(item_code,category,name,asset_key,coin_price,is_active,sort_order) values
('royal_gold','profile_frame','الإطار الملكي','gold',null,false,10),
('amethyst','profile_frame','إطار الجمشت','purple',null,false,20),
('ice_blue','profile_frame','إطار الجليد','diamond',null,false,30),
('aurora','room_background','الشفق القطبي','aurora',null,false,110),
('mountains','room_background','الجبال','mountains',null,false,120),
('night_sky','room_background','سماء الليل','night_sky',null,false,130),
('ocean','room_background','المحيط','ocean',null,false,140),
('forest','room_background','الغابة','forest',null,false,150),
('desert','room_background','الصحراء','desert',null,false,160),
('city','room_background','المدينة','city',null,false,170),
('purple','room_background','ليلة بنفسجية','purple',null,false,180),
('lake','room_background','البحيرة','lake',null,false,190),
('galaxy','room_background','المجرة','galaxy',null,false,200),
('mic_gold','mic_frame','إطار مايك ذهبي','gold',null,false,210),
('mic_purple','mic_frame','إطار مايك بنفسجي','purple',null,false,220),
('mic_diamond','mic_frame','إطار مايك ألماسي','diamond',null,false,230),
('gold_post','post_background','لمسة ذهبية','gold_post',null,false,310),
('purple_post','post_background','ليلكي','purple_post',null,false,320)
on conflict(item_code) do nothing;

-- Preserve every existing transaction type and add the cosmetic-purchase type.
alter table public.wallet_transactions
  drop constraint if exists wallet_transactions_transaction_type_check;
alter table public.wallet_transactions
  add constraint wallet_transactions_transaction_type_check
  check (transaction_type = any (array[
    'topup','gift_sent','gift_received','adjustment','refund','store_purchase'
  ]::text[]));

-- Existing VIP trigger watches a legacy spelling that is not allowed by the wallet constraint.
-- This additive trigger uses the actual supported 'topup' transaction type.
create or replace function private.track_vip_points_on_topup()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
begin
  if new.transaction_type = 'topup' and new.amount > 0 then
    update public.profiles
    set vip_points = vip_points + new.amount,
        vip_level = least(10, 1 + ((vip_points + new.amount) / 10000)::integer)
    where id = new.user_id;
  end if;
  return new;
end;
$function$;

drop trigger if exists wallet_transactions_track_vip_topup on public.wallet_transactions;
create trigger wallet_transactions_track_vip_topup
after insert on public.wallet_transactions
for each row execute function private.track_vip_points_on_topup();

create or replace function private.admin_grant_wallet_credit(
  target_user uuid, amount bigint, reason text
)
returns bigint
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare new_balance bigint;
begin
  if private.get_current_role() <> 'super_admin' then
    raise exception 'Only the system owner can grant wallet credit';
  end if;
  if target_user is null or amount is null or amount <= 0 then
    raise exception 'Credit amount must be positive';
  end if;
  if char_length(coalesce(reason,'')) < 3 or char_length(reason) > 300 then
    raise exception 'A reason is required';
  end if;
  insert into public.wallet_accounts(user_id,balance)
  values(target_user,0) on conflict(user_id) do nothing;
  update public.wallet_accounts
  set balance = balance + amount, updated_at = now()
  where user_id = target_user
  returning balance into new_balance;
  if not found then raise exception 'User wallet not found'; end if;
  insert into public.wallet_transactions(user_id,amount,transaction_type,description)
  values(target_user,amount,'topup',reason);
  return new_balance;
end;
$function$;

create or replace function private.purchase_store_item(p_item_id uuid)
returns uuid
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare
  buyer uuid := auth.uid();
  item public.store_items%rowtype;
  current_balance bigint;
  inventory_id uuid;
begin
  if buyer is null then raise exception 'Authentication required'; end if;
  select * into item
  from public.store_items
  where id = p_item_id and is_active = true and coin_price is not null
  for share;
  if not found then raise exception 'Store item is unavailable'; end if;

  insert into public.wallet_accounts(user_id,balance)
  values(buyer,0) on conflict(user_id) do nothing;
  select balance into current_balance
  from public.wallet_accounts where user_id = buyer for update;

  if exists(select 1 from public.user_inventory where user_id=buyer and item_id=item.id) then
    raise exception 'Item already owned';
  end if;
  if current_balance < item.coin_price then raise exception 'Insufficient balance'; end if;

  update public.wallet_accounts
  set balance = balance - item.coin_price, updated_at = now()
  where user_id = buyer;

  insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description)
  values(buyer,-item.coin_price,'store_purchase',item.id,'Store purchase: '||item.name);

  insert into public.user_inventory(user_id,item_id,source)
  values(buyer,item.id,'purchase')
  returning id into inventory_id;

  return inventory_id;
end;
$function$;

create or replace function private.admin_activate_vip_subscription(target_user uuid)
returns timestamptz
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare new_expiry timestamptz;
begin
  if private.get_current_role() <> 'super_admin' then
    raise exception 'Only the system owner can activate VIP subscriptions';
  end if;
  if target_user is null then raise exception 'User is required'; end if;
  update public.profiles
  set vip_subscription_expires_at =
    greatest(coalesce(vip_subscription_expires_at,now()),now()) + interval '30 days'
  where id = target_user
  returning vip_subscription_expires_at into new_expiry;
  if not found then raise exception 'User profile not found'; end if;
  return new_expiry;
end;
$function$;

grant usage on schema private to authenticated;
grant execute on function private.admin_grant_wallet_credit(uuid,bigint,text) to authenticated;
grant execute on function private.purchase_store_item(uuid) to authenticated;
grant execute on function private.admin_activate_vip_subscription(uuid) to authenticated;

create or replace function public.admin_grant_wallet_credit(p_user_id uuid,p_amount bigint,p_reason text)
returns bigint
language sql
set search_path to 'pg_catalog','private'
as $function$
  select private.admin_grant_wallet_credit(p_user_id,p_amount,p_reason);
$function$;

create or replace function public.purchase_store_item(p_item_id uuid)
returns uuid
language sql
set search_path to 'pg_catalog','private'
as $function$
  select private.purchase_store_item(p_item_id);
$function$;

create or replace function public.admin_activate_vip_subscription(p_user_id uuid)
returns timestamptz
language sql
set search_path to 'pg_catalog','private'
as $function$
  select private.admin_activate_vip_subscription(p_user_id);
$function$;

revoke all on function public.admin_grant_wallet_credit(uuid,bigint,text) from public,anon;
revoke all on function public.purchase_store_item(uuid) from public,anon;
revoke all on function public.admin_activate_vip_subscription(uuid) from public,anon;
grant execute on function public.admin_grant_wallet_credit(uuid,bigint,text) to authenticated;
grant execute on function public.purchase_store_item(uuid) to authenticated;
grant execute on function public.admin_activate_vip_subscription(uuid) to authenticated;

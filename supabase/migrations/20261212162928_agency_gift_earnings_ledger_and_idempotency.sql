alter table public.gift_events add column if not exists request_key text;
create unique index if not exists gift_events_sender_request_key_unique
  on public.gift_events(sender_id,request_key) where request_key is not null;

create table if not exists public.agency_gift_earnings (
  id uuid primary key default gen_random_uuid(),
  gift_event_id uuid not null unique references public.gift_events(id) on delete restrict,
  agency_id uuid not null references public.agencies(id) on delete restrict,
  host_id uuid not null references auth.users(id) on delete restrict,
  agent_id uuid not null references auth.users(id) on delete restrict,
  eligible_gift_coins bigint not null check (eligible_gift_coins>0),
  host_percent numeric(5,2) not null default 40 check(host_percent>=0),
  agent_percent numeric(5,2) not null default 30 check(agent_percent>=0),
  app_percent numeric(5,2) not null default 30 check(app_percent>=0),
  host_share_coins bigint not null check(host_share_coins>=0),
  agent_share_coins bigint not null check(agent_share_coins>=0),
  app_share_coins bigint not null check(app_share_coins>=0),
  created_at timestamptz not null default now(),
  constraint agency_gift_earnings_percent_total check(host_percent+agent_percent+app_percent=100),
  constraint agency_gift_earnings_share_total check(host_share_coins+agent_share_coins+app_share_coins=eligible_gift_coins)
);
create index if not exists agency_gift_earnings_agency_created_idx on public.agency_gift_earnings(agency_id,created_at desc);
create index if not exists agency_gift_earnings_host_created_idx on public.agency_gift_earnings(host_id,created_at desc);
alter table public.agency_gift_earnings enable row level security;
revoke all on public.agency_gift_earnings from anon,authenticated;
grant select on public.agency_gift_earnings to authenticated;
drop policy if exists agency_gift_earnings_read_own_or_agent on public.agency_gift_earnings;
create policy agency_gift_earnings_read_own_or_agent on public.agency_gift_earnings
for select to authenticated using (
  host_id=auth.uid()
  or exists(select 1 from public.agencies a where a.id=agency_id and a.owner_id=auth.uid())
);

create or replace function private.send_gift(p_recipient_id uuid,p_gift_id uuid,p_quantity integer default 1,p_room_id uuid default null,p_request_key text default null)
returns uuid language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare
  sender uuid:=auth.uid(); gift_row public.gifts%rowtype; total bigint; event_id uuid; sender_balance bigint;
  prior public.gift_events%rowtype; v_agency_id uuid; v_agent_id uuid;
  v_host_share bigint; v_agent_share bigint; v_app_share bigint;
begin
  if sender is null then raise exception 'Authentication required'; end if;
  if p_recipient_id is null or p_recipient_id=sender then raise exception 'Invalid recipient'; end if;
  if p_quantity is null or p_quantity<1 or p_quantity>100 then raise exception 'Invalid quantity'; end if;
  if p_request_key is not null then
    if length(p_request_key)<8 or length(p_request_key)>128 then raise exception 'Invalid gift request key'; end if;
    perform pg_advisory_xact_lock(hashtextextended(sender::text||':'||p_request_key,0));
    select * into prior from public.gift_events where sender_id=sender and request_key=p_request_key;
    if found then
      if prior.recipient_id<>p_recipient_id or prior.gift_id<>p_gift_id or prior.quantity<>p_quantity or prior.room_id is distinct from p_room_id then
        raise exception 'Gift request key was already used for a different gift';
      end if;
      return prior.id;
    end if;
  end if;
  if p_room_id is not null and (
    not exists(select 1 from public.room_members where room_id=p_room_id and user_id=sender)
    or not exists(select 1 from public.room_members where room_id=p_room_id and user_id=p_recipient_id)
  ) then raise exception 'Both users must be room participants'; end if;
  select * into gift_row from public.gifts where id=p_gift_id and is_active=true;
  if not found then raise exception 'Gift unavailable'; end if;
  total:=gift_row.coin_price*p_quantity;
  insert into public.wallet_accounts(user_id,balance) values(sender,0) on conflict(user_id) do nothing;
  select balance into sender_balance from public.wallet_accounts where user_id=sender for update;
  if sender_balance<total then raise exception 'Insufficient balance'; end if;
  update public.wallet_accounts set balance=balance-total,updated_at=now() where user_id=sender;
  insert into public.wallet_transactions(user_id,amount,transaction_type,description) values(sender,-total,'gift_sent',gift_row.name);
  insert into public.wallet_accounts(user_id,balance) values(p_recipient_id,0) on conflict(user_id) do nothing;
  update public.wallet_accounts set balance=balance+total,updated_at=now() where user_id=p_recipient_id;
  insert into public.wallet_transactions(user_id,amount,transaction_type,description) values(p_recipient_id,total,'gift_received',gift_row.name);
  insert into public.gift_events(sender_id,recipient_id,gift_id,room_id,quantity,total_coins,request_key)
    values(sender,p_recipient_id,p_gift_id,p_room_id,p_quantity,total,p_request_key) returning id into event_id;
  select m.agency_id,a.owner_id into v_agency_id,v_agent_id
  from public.agency_memberships m join public.agencies a on a.id=m.agency_id
  where m.host_id=p_recipient_id and m.status='active' and a.status='active'
  order by m.reviewed_at desc nulls last limit 1;
  if v_agency_id is not null and v_agent_id is not null then
    v_host_share:=(total*40)/100;
    v_agent_share:=(total*30)/100;
    v_app_share:=total-v_host_share-v_agent_share;
    insert into public.agency_gift_earnings(
      gift_event_id,agency_id,host_id,agent_id,eligible_gift_coins,
      host_percent,agent_percent,app_percent,host_share_coins,agent_share_coins,app_share_coins
    ) values(event_id,v_agency_id,p_recipient_id,v_agent_id,total,40,30,30,v_host_share,v_agent_share,v_app_share)
    on conflict(gift_event_id) do nothing;
  end if;
  return event_id;
end $$;

create or replace function private.send_gift(p_recipient_id uuid,p_gift_id uuid,p_quantity integer default 1,p_room_id uuid default null)
returns uuid language sql security definer set search_path='pg_catalog','public','private'
as $$ select private.send_gift(p_recipient_id,p_gift_id,p_quantity,p_room_id,null); $$;

create or replace function public.send_gift(p_recipient_id uuid,p_gift_id uuid,p_quantity integer,p_room_id uuid,p_request_key text)
returns uuid language sql set search_path='pg_catalog','private'
as $$ select private.send_gift(p_recipient_id,p_gift_id,p_quantity,p_room_id,p_request_key); $$;

revoke all on function private.send_gift(uuid,uuid,integer,uuid,text) from public,anon,authenticated;
revoke all on function public.send_gift(uuid,uuid,integer,uuid,text) from public,anon;
grant execute on function public.send_gift(uuid,uuid,integer,uuid,text) to authenticated;
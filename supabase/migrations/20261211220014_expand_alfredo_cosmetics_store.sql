-- Expand Alfredo Chat cosmetics catalog without changing existing purchase functions.
alter table public.store_items
  drop constraint if exists store_items_category_check;
alter table public.store_items
  add constraint store_items_category_check
  check (category = any (array[
    'profile_frame','room_background','mic_frame','post_background',
    'animated_profile_frame','entrance_effect','animated_name','identity_card',
    'animated_room_background','achievement_badge','mic_effect',
    'seasonal_item','royal_bundle','seasonal_gift'
  ]::text[]));

alter table public.store_items
  add column if not exists description text not null default '',
  add column if not exists description_en text not null default '',
  add column if not exists rarity text not null default 'common',
  add column if not exists animation_key text not null default '',
  add column if not exists is_limited boolean not null default false,
  add column if not exists starts_at timestamptz,
  add column if not exists ends_at timestamptz,
  add column if not exists stock_limit integer,
  add column if not exists stock_sold integer not null default 0,
  add column if not exists campaign_key text,
  add column if not exists item_metadata jsonb not null default '{}'::jsonb;

alter table public.store_items
  add constraint store_items_rarity_check check (rarity = any (array['common','rare','epic','legendary','mythic']::text[])),
  add constraint store_items_stock_check check (stock_limit is null or stock_limit >= 0),
  add constraint store_items_stock_sold_check check (stock_sold >= 0 and (stock_limit is null or stock_sold <= stock_limit));

create index if not exists store_items_campaign_window_idx on public.store_items (is_active, starts_at, ends_at) where is_limited = true;

alter table public.gifts
  add column if not exists is_seasonal boolean not null default false,
  add column if not exists starts_at timestamptz,
  add column if not exists ends_at timestamptz,
  add column if not exists rarity text not null default 'common',
  add column if not exists animation_key text not null default '',
  add constraint gifts_rarity_check check (rarity = any (array['common','rare','epic','legendary','mythic']::text[]));

create table if not exists public.store_bundle_contents (
  bundle_item_id uuid not null references public.store_items(id) on delete cascade,
  included_item_id uuid not null references public.store_items(id) on delete restrict,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  primary key (bundle_item_id, included_item_id),
  check (bundle_item_id <> included_item_id)
);
alter table public.store_bundle_contents enable row level security;
create policy store_bundle_contents_admin_manage on public.store_bundle_contents for all to authenticated
  using ((select private.has_any_role(array['admin','super_admin']::text[])))
  with check ((select private.has_any_role(array['admin','super_admin']::text[])));
create policy store_bundle_contents_active_read on public.store_bundle_contents for select to authenticated
  using (exists (select 1 from public.store_items s where s.id = bundle_item_id and s.is_active = true));
grant select, insert, update, delete on public.store_bundle_contents to authenticated;

create table if not exists public.user_cosmetic_loadout (
  user_id uuid not null references auth.users(id) on delete cascade,
  slot text not null,
  item_id uuid not null references public.store_items(id) on delete restrict,
  updated_at timestamptz not null default now(),
  primary key (user_id, slot),
  check (slot = any (array['profile_frame','entrance_effect','animated_name','identity_card','room_background','mic_effect','achievement_badge']::text[]))
);
alter table public.user_cosmetic_loadout enable row level security;
create policy user_cosmetic_loadout_owner_read on public.user_cosmetic_loadout for select to authenticated
  using ((select auth.uid()) = user_id);
grant select on public.user_cosmetic_loadout to authenticated;

create or replace function private.purchase_advanced_store_item(p_item_id uuid)
returns uuid language plpgsql security definer set search_path = pg_catalog, public, private
as $function$
declare buyer uuid := auth.uid(); item public.store_items%rowtype; current_balance bigint; inventory_id uuid;
begin
  if buyer is null then raise exception 'Authentication required'; end if;
  select * into item from public.store_items
  where id=p_item_id and category in ('animated_profile_frame','entrance_effect','animated_name','identity_card','animated_room_background','achievement_badge','mic_effect','seasonal_item','royal_bundle','seasonal_gift')
    and is_active=true and coin_price is not null and coin_price>0 for update;
  if not found then raise exception 'Store item is unavailable'; end if;
  if item.starts_at is not null and now()<item.starts_at then raise exception 'Store item campaign has not started'; end if;
  if item.ends_at is not null and now()>=item.ends_at then raise exception 'Store item campaign has ended'; end if;
  if item.stock_limit is not null and item.stock_sold>=item.stock_limit then raise exception 'Store item is sold out'; end if;
  if exists(select 1 from public.user_inventory where user_id=buyer and item_id=item.id) then raise exception 'Item already owned'; end if;
  insert into public.wallet_accounts(user_id,balance) values(buyer,0) on conflict(user_id) do nothing;
  select balance into current_balance from public.wallet_accounts where user_id=buyer for update;
  if current_balance<item.coin_price then raise exception 'Insufficient balance'; end if;
  update public.wallet_accounts set balance=balance-item.coin_price,updated_at=now() where user_id=buyer;
  insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description)
    values(buyer,-item.coin_price,'store_purchase',item.id,'Advanced store purchase: '||item.name);
  insert into public.user_inventory(user_id,item_id,source) values(buyer,item.id,'purchase') returning id into inventory_id;
  update public.store_items set stock_sold=stock_sold+1,updated_at=now() where id=item.id;
  if item.category='royal_bundle' then
    insert into public.user_inventory(user_id,item_id,source)
    select buyer,c.included_item_id,'purchase' from public.store_bundle_contents c where c.bundle_item_id=item.id
    on conflict(user_id,item_id) do nothing;
  end if;
  return inventory_id;
end; $function$;

create or replace function public.purchase_advanced_store_item(p_item_id uuid)
returns uuid language sql set search_path=pg_catalog,private
as $function$ select private.purchase_advanced_store_item(p_item_id); $function$;
revoke all on function public.purchase_advanced_store_item(uuid) from public,anon;
grant execute on function public.purchase_advanced_store_item(uuid) to authenticated;

create or replace function private.equip_store_item(p_item_id uuid,p_slot text)
returns void language plpgsql security definer set search_path=pg_catalog,public,private
as $function$
declare buyer uuid:=auth.uid(); item public.store_items%rowtype;
begin
  if buyer is null then raise exception 'Authentication required'; end if;
  if p_slot not in ('profile_frame','entrance_effect','animated_name','identity_card','room_background','mic_effect','achievement_badge') then raise exception 'Invalid cosmetic slot'; end if;
  select s.* into item from public.store_items s join public.user_inventory ui on ui.item_id=s.id
  where s.id=p_item_id and ui.user_id=buyer for share of s;
  if not found then raise exception 'Cosmetic is not owned'; end if;
  if not (
    (p_slot='profile_frame' and item.category in ('profile_frame','animated_profile_frame')) or
    (p_slot='entrance_effect' and item.category='entrance_effect') or
    (p_slot='animated_name' and item.category='animated_name') or
    (p_slot='identity_card' and item.category='identity_card') or
    (p_slot='room_background' and item.category in ('room_background','animated_room_background')) or
    (p_slot='mic_effect' and item.category in ('mic_frame','mic_effect')) or
    (p_slot='achievement_badge' and item.category='achievement_badge')
  ) then raise exception 'Item does not fit this cosmetic slot'; end if;
  insert into public.user_cosmetic_loadout(user_id,slot,item_id,updated_at) values(buyer,p_slot,p_item_id,now())
  on conflict(user_id,slot) do update set item_id=excluded.item_id,updated_at=now();
end; $function$;

create or replace function public.equip_store_item(p_item_id uuid,p_slot text)
returns void language sql set search_path=pg_catalog,private
as $function$ select private.equip_store_item(p_item_id,p_slot); $function$;
revoke all on function public.equip_store_item(uuid,text) from public,anon;
grant execute on function public.equip_store_item(uuid,text) to authenticated;

insert into public.store_items(item_code,category,name,name_en,asset_key,description,description_en,rarity,animation_key,is_limited,coin_price,is_active,sort_order,campaign_key)
values
('frame_solar_flare','animated_profile_frame','إطار التوهج الشمسي','Solar Flare Frame','frame_solar_flare','إطار متحرك حول الصورة الشخصية بتدرج ذهبي','Animated golden gradient around the avatar','epic','orbit_gold',false,null,false,410,null),
('frame_void_crown','animated_profile_frame','إطار تاج الفراغ','Void Crown Frame','frame_void_crown','إطار ملكي متحرك بتفاصيل بنفسجية','Animated royal frame with purple details','legendary','void_crown',false,null,false,420,null),
('entrance_phoenix','entrance_effect','دخولية العنقاء','Phoenix Arrival','entrance_phoenix','تأثير دخول ناري أسطوري عند دخول الروم','Legendary phoenix entrance effect','legendary','phoenix_burst',false,null,false,510,null),
('entrance_celestial','entrance_effect','دخولية سماوية','Celestial Arrival','entrance_celestial','هالة سماوية ذهبية عند دخول الروم','Golden celestial arrival aura','mythic','celestial_gate',false,null,false,520,null),
('name_nebula','animated_name','اسم السديم','Nebula Name','name_nebula','تأثير متحرك للاسم بألوان مجرية','Animated galaxy effect for the display name','epic','nebula_shimmer',false,null,false,610,null),
('name_royal_gold','animated_name','الاسم الملكي الذهبي','Royal Gold Name','name_royal_gold','حركة ذهبية ناعمة حول الاسم','Subtle animated golden name treatment','legendary','royal_gold_sweep',false,null,false,620,null),
('identity_emperor','identity_card','بطاقة الإمبراطور','Emperor ID Card','identity_emperor','بطاقة تعريف شخصية بتصميم إمبراطوري','Imperial personal identity card','legendary','identity_royal',false,null,false,710,null),
('identity_galaxy','identity_card','بطاقة المجرة','Galaxy ID Card','identity_galaxy','بطاقة تعريف بلمسات فضائية','Cosmic personal identity card','epic','identity_galaxy',false,null,false,720,null),
('room_animated_aurora','animated_room_background','شفق متحرك','Animated Aurora Room','room_animated_aurora','خلفية شفق قطبي متحركة للروم','Animated aurora room background','epic','aurora_flow',false,null,false,810,null),
('room_animated_galaxy','animated_room_background','مجرة متحركة','Animated Galaxy Room','room_animated_galaxy','خلفية مجرية متحركة للروم','Animated galaxy room background','legendary','galaxy_drift',false,null,false,820,null),
('badge_comet','achievement_badge','شارة المذنب النادر','Rare Comet Badge','badge_comet','شارة إنجاز نادرة بجانب الاسم','Rare achievement badge beside the name','rare','comet_trail',false,null,false,910,null),
('badge_legend','achievement_badge','شارة الأسطورة','Legend Badge','badge_legend','شارة إنجاز أسطورية متوهجة','Legendary glowing achievement badge','mythic','legendary_pulse',false,null,false,920,null),
('mic_stardust','mic_effect','تأثير غبار النجوم','Stardust Mic Effect','mic_stardust','تأثير متحرك حول مقعد المايك','Animated effect around the microphone seat','epic','stardust_ring',false,null,false,1010,null),
('mic_flame','mic_effect','تأثير اللهب الملكي','Royal Flame Mic Effect','mic_flame','هالة لهب ملكية حول المايك','Royal flame aura around the mic','legendary','royal_flame',false,null,false,1020,null),
('season_winter_crown','seasonal_item','تاج الشتاء المحدود','Winter Crown','season_winter_crown','عنصر موسمي محدود لفترة الشتاء','Limited seasonal winter cosmetic','legendary','winter_spark',true,null,false,1110,'winter'),
('season_new_year','seasonal_item','تاج العام الجديد','New Year Crown','season_new_year','عنصر احتفالي محدود للموسم','Limited festive seasonal cosmetic','epic','new_year_glitter',true,null,false,1120,'new_year'),
('seasonal_gift_snow','seasonal_gift','هدية ندفة الثلج','Snowflake Gift','seasonal_gift_snow','هدية موسمية بتأثير ثلجي','Seasonal gift with a snow effect','rare','snowflake_burst',true,null,false,1210,'winter'),
('seasonal_gift_celestial','seasonal_gift','هدية النجم السماوي','Celestial Star Gift','seasonal_gift_celestial','هدية موسمية بتأثير نجمي','Seasonal gift with a star effect','legendary','starfall',true,null,false,1220,'celebration'),
('bundle_royal_essentials','royal_bundle','المجموعة الملكية','Royal Essentials Bundle','bundle_royal_essentials','مجموعة متكاملة من الإطار والاسم والمايك','A complete frame, name and mic cosmetics bundle','legendary','royal_bundle_glow',false,null,false,1310,null),
('bundle_royal_legend','royal_bundle','مجموعة الأساطير الملكية','Royal Legends Bundle','bundle_royal_legend','حزمة ملكية من العناصر الأسطورية','A royal bundle of legendary cosmetics','mythic','royal_legend_aura',false,null,false,1320,null)
on conflict(item_code) do nothing;

insert into public.store_bundle_contents(bundle_item_id,included_item_id,sort_order)
select b.id,i.id,v.sort_order from (values
('bundle_royal_essentials','frame_solar_flare',10),('bundle_royal_essentials','name_royal_gold',20),('bundle_royal_essentials','mic_stardust',30),
('bundle_royal_legend','frame_void_crown',10),('bundle_royal_legend','entrance_celestial',20),('bundle_royal_legend','name_nebula',30),('bundle_royal_legend','identity_emperor',40),('bundle_royal_legend','badge_legend',50)
) as v(bundle_code,item_code,sort_order)
join public.store_items b on b.item_code=v.bundle_code
join public.store_items i on i.item_code=v.item_code
on conflict(bundle_item_id,included_item_id) do nothing;

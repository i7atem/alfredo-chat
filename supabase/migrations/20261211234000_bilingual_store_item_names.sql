alter table public.store_items
  add column if not exists name_en text not null default '';

update public.store_items set name_en = case item_code
  when 'royal_gold' then 'Royal Gold Frame'
  when 'amethyst' then 'Amethyst Frame'
  when 'ice_blue' then 'Ice Blue Frame'
  when 'aurora' then 'Aurora'
  when 'mountains' then 'Mountains'
  when 'night_sky' then 'Night Sky'
  when 'ocean' then 'Ocean'
  when 'forest' then 'Forest'
  when 'desert' then 'Desert'
  when 'city' then 'City Lights'
  when 'purple' then 'Purple Night'
  when 'lake' then 'Lake'
  when 'galaxy' then 'Galaxy'
  when 'mic_gold' then 'Gold Mic Frame'
  when 'mic_purple' then 'Purple Mic Frame'
  when 'mic_diamond' then 'Diamond Mic Frame'
  when 'gold_post' then 'Golden Touch'
  when 'purple_post' then 'Lilac'
  else name_en
end;

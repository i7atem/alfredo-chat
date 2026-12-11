insert into public.gifts(name,image_url,coin_price,is_active,sort_order,is_seasonal,rarity,animation_key)
values
('هدية ندفة الثلج',null,1,false,900,true,'rare','snowflake_burst'),
('هدية النجم السماوي',null,1,false,910,true,'legendary','starfall')
on conflict do nothing;

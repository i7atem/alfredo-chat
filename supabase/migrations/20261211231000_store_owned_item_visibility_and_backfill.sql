-- Keep already-equipped cosmetics available to their owners even if delisted.
drop policy if exists store_items_active_read on public.store_items;
create policy store_items_active_read on public.store_items
  for select to authenticated
  using (
    is_active
    or private.has_any_role(array['admin','super_admin'])
    or exists (
      select 1 from public.user_inventory ui
      where ui.item_id = store_items.id and ui.user_id = auth.uid()
    )
  );

-- Preserve ownership of any cosmetic already equipped before the shop existed.
insert into public.user_inventory(user_id,item_id,source)
select p.id,si.id,'admin_grant'
from public.profiles p
join public.store_items si
  on si.category='profile_frame' and si.asset_key=p.profile_frame
where coalesce(p.profile_frame,'default') not in ('default','none')
on conflict(user_id,item_id) do nothing;

insert into public.user_inventory(user_id,item_id,source)
select r.owner_id,si.id,'admin_grant'
from public.rooms r
join public.store_items si
  on si.category='room_background' and si.asset_key=r.background_key
where coalesce(r.background_key,'aurora') not in ('aurora','default','none')
on conflict(user_id,item_id) do nothing;

insert into public.user_inventory(user_id,item_id,source)
select r.owner_id,si.id,'admin_grant'
from public.rooms r
join public.store_items si
  on si.category='mic_frame' and si.asset_key=r.mic_frame
where coalesce(r.mic_frame,'default') not in ('default','none')
on conflict(user_id,item_id) do nothing;

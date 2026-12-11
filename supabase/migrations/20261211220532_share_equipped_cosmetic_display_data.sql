drop policy if exists user_cosmetic_loadout_owner_read on public.user_cosmetic_loadout;
create policy user_cosmetic_loadout_public_cosmetic_read on public.user_cosmetic_loadout for select to authenticated using (true);
drop policy if exists store_items_active_read on public.store_items;
create policy store_items_active_read on public.store_items for select to authenticated
using (
 is_active
 or (select private.has_any_role(array['admin','super_admin']::text[]))
 or exists(select 1 from public.user_inventory ui where ui.item_id=store_items.id and ui.user_id=(select auth.uid()))
 or exists(select 1 from public.user_cosmetic_loadout l where l.item_id=store_items.id)
);

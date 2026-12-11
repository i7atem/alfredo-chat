drop policy if exists store_bundle_contents_admin_manage on public.store_bundle_contents;
drop policy if exists store_bundle_contents_active_read on public.store_bundle_contents;
create policy store_bundle_contents_read on public.store_bundle_contents for select to authenticated
using ((select private.has_any_role(array['admin','super_admin']::text[])) or exists(select 1 from public.store_items s where s.id=bundle_item_id and s.is_active=true));
create policy store_bundle_contents_admin_insert on public.store_bundle_contents for insert to authenticated
with check ((select private.has_any_role(array['admin','super_admin']::text[])));
create policy store_bundle_contents_admin_update on public.store_bundle_contents for update to authenticated
using ((select private.has_any_role(array['admin','super_admin']::text[])))
with check ((select private.has_any_role(array['admin','super_admin']::text[])));
create policy store_bundle_contents_admin_delete on public.store_bundle_contents for delete to authenticated
using ((select private.has_any_role(array['admin','super_admin']::text[])));
create index if not exists store_bundle_contents_included_item_idx on public.store_bundle_contents(included_item_id);
create index if not exists user_cosmetic_loadout_item_idx on public.user_cosmetic_loadout(item_id);

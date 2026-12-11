-- Tighten store RLS policy shape and avoid per-row auth function evaluation.
drop policy if exists store_items_admin_manage on public.store_items;
drop policy if exists store_items_active_read on public.store_items;
create policy store_items_active_read on public.store_items
  for select to authenticated
  using (
    is_active
    or (select private.has_any_role(array['admin','super_admin']))
    or exists (
      select 1 from public.user_inventory ui
      where ui.item_id = store_items.id and ui.user_id = (select auth.uid())
    )
  );

create policy store_items_admin_insert on public.store_items
  for insert to authenticated
  with check ((select private.has_any_role(array['admin','super_admin'])));

create policy store_items_admin_update on public.store_items
  for update to authenticated
  using ((select private.has_any_role(array['admin','super_admin'])))
  with check ((select private.has_any_role(array['admin','super_admin'])));

create policy store_items_admin_delete on public.store_items
  for delete to authenticated
  using ((select private.has_any_role(array['admin','super_admin'])));

drop policy if exists user_inventory_owner_read on public.user_inventory;
create policy user_inventory_owner_read on public.user_inventory
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or (select private.has_any_role(array['admin','super_admin']))
  );

create index if not exists user_inventory_item_idx on public.user_inventory(item_id);

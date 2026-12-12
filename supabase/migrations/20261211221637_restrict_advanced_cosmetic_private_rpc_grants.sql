revoke all on function private.purchase_advanced_store_item(uuid) from public,anon;
revoke all on function private.equip_store_item(uuid,text) from public,anon;
grant usage on schema private to authenticated;
grant execute on function private.purchase_advanced_store_item(uuid) to authenticated;
grant execute on function private.equip_store_item(uuid,text) to authenticated;

grant execute on function private.admin_change_member_code(uuid,text,text) to authenticated;
grant execute on function private.admin_update_member_profile(uuid,text,text) to authenticated;
grant execute on function private.admin_update_room(uuid,text,text,text,text,integer,boolean,text) to authenticated;
grant execute on function private.admin_set_app_setting(text,jsonb,text) to authenticated;
grant execute on function private.admin_delete_room(uuid,text) to authenticated;
revoke execute on function private.admin_grant_wallet_credit(uuid,bigint,text) from anon;

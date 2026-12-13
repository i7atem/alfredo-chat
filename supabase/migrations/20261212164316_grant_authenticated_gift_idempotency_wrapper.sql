grant execute on function private.send_gift(uuid,uuid,integer,uuid,text) to authenticated;
revoke all on function private.send_gift(uuid,uuid,integer,uuid,text) from public,anon;
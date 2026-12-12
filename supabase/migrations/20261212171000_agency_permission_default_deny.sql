create or replace function private.has_admin_permission(p_permission text) returns boolean
language plpgsql stable security definer set search_path='pg_catalog','private' as $$
declare v_role text; v_allowed boolean;
begin
 if auth.uid() is null then return false; end if;
 v_role:=private.get_current_role();
 if v_role='super_admin' then return true; end if;
 if v_role<>'admin' then return false; end if;
 select allowed into v_allowed from private.user_admin_permissions where user_id=auth.uid() and permission_key=p_permission;
 if p_permission='agencies_manage' then return coalesce(v_allowed,false); end if;
 return coalesce(v_allowed,true);
end; $$;
revoke all on function private.has_admin_permission(text) from public,anon;
grant execute on function private.has_admin_permission(text) to authenticated;

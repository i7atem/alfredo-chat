create or replace function private.set_member_role(target_user uuid,new_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public','private' as $$
declare actor_role text; old_role text;
begin
 actor_role:=private.get_current_role();
 if actor_role<>'super_admin' and not private.has_admin_permission('role_management') then raise exception 'Not authorized'; end if;
 if target_user is null or target_user=auth.uid() then raise exception 'Cannot change your own role'; end if;
 if new_role not in ('member','support','admin') then raise exception 'Invalid role'; end if;
 if actor_role='admin' and new_role='admin' then raise exception 'Only the system owner can appoint admins'; end if;
 select role into old_role from private.user_roles where user_id=target_user for update;
 if not found then raise exception 'User not found'; end if;
 if actor_role='admin' and old_role='admin' then raise exception 'Only the system owner can change administrator roles'; end if;
 if old_role='super_admin' then raise exception 'System owner role is protected'; end if;
 update private.user_roles set role=new_role where user_id=target_user;
 if new_role<>'admin' then
  delete from private.user_admin_permissions where user_id=target_user;
 else
  insert into private.user_admin_permissions(user_id,permission_key,allowed,updated_by)
  values(target_user,'content_manage',false,auth.uid())
  on conflict(user_id,permission_key) do nothing;
 end if;
 perform private.record_admin_audit('member_role_changed','member',target_user::text,'Role updated from admin panel',jsonb_build_object('role',old_role),jsonb_build_object('role',new_role),jsonb_build_object('source','admin_panel'));
end; $$;

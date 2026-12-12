create or replace function public.get_my_admin_permissions() returns jsonb
language plpgsql stable security definer set search_path='pg_catalog','private','public' as $$
declare v_role text;
begin
 v_role:=private.get_current_role();
 if v_role='support' then return '{}'::jsonb; end if;
 if v_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 return coalesce((select jsonb_object_agg(c.permission_key,case when v_role='super_admin' then true else coalesce(p.allowed,true) end)
 from private.admin_permission_catalog c left join private.user_admin_permissions p on p.permission_key=c.permission_key and p.user_id=auth.uid()),'{}'::jsonb);
end; $$;
revoke all on function public.get_my_admin_permissions() from public,anon;
grant execute on function public.get_my_admin_permissions() to authenticated;
create or replace function public.admin_list_permission_assignments()
returns table(user_id uuid,display_name text,user_code text,permission_key text,label_ar text,label_en text,description_ar text,description_en text,allowed boolean,has_override boolean)
language plpgsql stable security definer set search_path='pg_catalog','public','private' as $$
begin
 if private.get_current_role()<>'super_admin' then raise exception 'Not authorized'; end if;
 return query select r.user_id,p.display_name,p.user_code,c.permission_key,c.label_ar,c.label_en,c.description_ar,c.description_en,coalesce(o.allowed,true),o.user_id is not null
 from private.user_roles r join public.profiles p on p.id=r.user_id cross join private.admin_permission_catalog c
 left join private.user_admin_permissions o on o.user_id=r.user_id and o.permission_key=c.permission_key
 where r.role='admin' order by p.display_name,c.sort_order;
end; $$;
revoke all on function public.admin_list_permission_assignments() from public,anon;
grant execute on function public.admin_list_permission_assignments() to authenticated;
create or replace function private.set_member_role(target_user uuid,new_role text) returns void
language plpgsql security definer set search_path='pg_catalog','public','private' as $$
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
 if new_role<>'admin' then delete from private.user_admin_permissions where user_id=target_user; end if;
 perform private.record_admin_audit('member_role_changed','member',target_user::text,'Role updated from admin panel',jsonb_build_object('role',old_role),jsonb_build_object('role',new_role),jsonb_build_object('source','admin_panel'));
end; $$;

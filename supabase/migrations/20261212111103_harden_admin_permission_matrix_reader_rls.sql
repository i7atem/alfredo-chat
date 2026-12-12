grant select on private.admin_permission_catalog to authenticated;
grant select on private.user_admin_permissions to authenticated;
grant select on private.user_roles to authenticated;
create policy admin_permission_catalog_read on private.admin_permission_catalog for select to authenticated using (true);
create policy user_admin_permissions_self_or_owner_read on private.user_admin_permissions for select to authenticated
using (user_id=auth.uid() or private.get_current_role()='super_admin');
create policy user_roles_owner_read on private.user_roles for select to authenticated
using (private.get_current_role()='super_admin');
create or replace function public.get_my_admin_permissions()
returns jsonb language plpgsql stable security invoker set search_path='pg_catalog','private','public' as $$
declare v_role text;
begin
 v_role:=private.get_current_role();
 if v_role='support' then return '{}'::jsonb; end if;
 if v_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 return coalesce((select jsonb_object_agg(c.permission_key,case when v_role='super_admin' then true else coalesce(p.allowed,true) end)
 from private.admin_permission_catalog c left join private.user_admin_permissions p on p.permission_key=c.permission_key and p.user_id=auth.uid()),'{}'::jsonb);
end; $$;
create or replace function public.admin_list_permission_assignments()
returns table(user_id uuid,display_name text,user_code text,permission_key text,label_ar text,label_en text,description_ar text,description_en text,allowed boolean,has_override boolean)
language plpgsql stable security invoker set search_path='pg_catalog','public','private' as $$
begin
 if private.get_current_role()<>'super_admin' then raise exception 'Not authorized'; end if;
 return query select r.user_id,p.display_name,p.user_code,c.permission_key,c.label_ar,c.label_en,c.description_ar,c.description_en,coalesce(o.allowed,true),o.user_id is not null
 from private.user_roles r join public.profiles p on p.id=r.user_id cross join private.admin_permission_catalog c
 left join private.user_admin_permissions o on o.user_id=r.user_id and o.permission_key=c.permission_key
 where r.role='admin' order by p.display_name,c.sort_order;
end; $$;

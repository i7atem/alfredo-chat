create or replace function public.get_my_admin_permissions() returns jsonb
language plpgsql stable security invoker set search_path='pg_catalog','private','public' as $$
declare v_role text;
begin
 v_role:=private.get_current_role();
 if v_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 return coalesce((
   select jsonb_object_agg(c.permission_key,
     case
       when v_role='super_admin' then true
       when c.permission_key='agencies_manage' then coalesce(p.allowed,false)
       else coalesce(p.allowed,true)
     end)
   from private.admin_permission_catalog c
   left join private.user_admin_permissions p on p.permission_key=c.permission_key and p.user_id=auth.uid()
 ),'{}'::jsonb);
end; $$;
revoke all on function public.get_my_admin_permissions() from public,anon;
grant execute on function public.get_my_admin_permissions() to authenticated;

create or replace function public.admin_list_permission_assignments()
returns table(user_id uuid,display_name text,user_code text,permission_key text,label_ar text,label_en text,description_ar text,description_en text,allowed boolean,has_override boolean)
language plpgsql stable security invoker set search_path='pg_catalog','public','private' as $$
begin
 if private.get_current_role()<>'super_admin' then raise exception 'Not authorized'; end if;
 return query
 select r.user_id,p.display_name,p.user_code,c.permission_key,c.label_ar,c.label_en,c.description_ar,c.description_en,
   case when c.permission_key='agencies_manage' then coalesce(o.allowed,false) else coalesce(o.allowed,true) end,
   o.user_id is not null
 from private.user_roles r
 join public.profiles p on p.id=r.user_id
 cross join private.admin_permission_catalog c
 left join private.user_admin_permissions o on o.user_id=r.user_id and o.permission_key=c.permission_key
 where r.role='admin'
 order by p.display_name,c.sort_order;
end; $$;
revoke all on function public.admin_list_permission_assignments() from public,anon;
grant execute on function public.admin_list_permission_assignments() to authenticated;

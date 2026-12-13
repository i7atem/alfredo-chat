create or replace function public.admin_list_permission_assignments()
returns table(user_id uuid,display_name text,user_code text,permission_key text,label_ar text,label_en text,description_ar text,description_en text,allowed boolean,has_override boolean)
language plpgsql stable security invoker set search_path='pg_catalog','public','private' as $$
begin
 if private.get_current_role()<>'super_admin' then raise exception 'Not authorized'; end if;
 return query
 with admin_members as (
  select m.user_id,m.display_name,m.user_code::text as user_code from private.admin_list_members() m where m.role='admin'
 )
 select r.user_id,a.display_name,a.user_code,c.permission_key,c.label_ar,c.label_en,c.description_ar,c.description_en,coalesce(o.allowed,true),o.user_id is not null
 from private.user_roles r join admin_members a on a.user_id=r.user_id cross join private.admin_permission_catalog c
 left join private.user_admin_permissions o on o.user_id=r.user_id and o.permission_key=c.permission_key
 where r.role='admin' order by a.display_name,c.sort_order;
end; $$;

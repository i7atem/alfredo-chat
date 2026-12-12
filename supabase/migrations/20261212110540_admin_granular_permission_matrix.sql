create table if not exists private.admin_permission_catalog (
 permission_key text primary key,label_ar text not null,label_en text not null,description_ar text not null,description_en text not null,sort_order integer not null default 0,is_sensitive boolean not null default false
);
create table if not exists private.user_admin_permissions (
 user_id uuid not null references auth.users(id) on delete cascade,
 permission_key text not null references private.admin_permission_catalog(permission_key) on delete cascade,
 allowed boolean not null,updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now(),
 primary key(user_id,permission_key)
);
create index if not exists user_admin_permissions_updated_by_idx on private.user_admin_permissions(updated_by);
insert into private.admin_permission_catalog(permission_key,label_ar,label_en,description_ar,description_en,sort_order,is_sensitive) values
('members_manage','إدارة الأعضاء','Member management','عرض وإدارة حسابات الأعضاء وقيودهم.','View and manage member accounts and restrictions.',10,false),
('rooms_manage','إدارة الرومات','Room management','تعديل الغرف وحالاتها وإدارتها.','Edit and manage rooms and their status.',20,false),
('reports_manage','إدارة البلاغات','Report moderation','مراجعة البلاغات وتحديث حالتها.','Review reports and update their status.',30,false),
('gifts_manage','إدارة الهدايا','Gift catalog','تعديل الهدايا وأسعارها وتفعيلها.','Edit gifts, prices and availability.',40,false),
('store_manage','إدارة المتجر','Store catalog','إدارة عناصر المتجر وأسعارها.','Manage store items and prices.',50,false),
('payments_review','مراجعة المدفوعات','Payment review','مراجعة طلبات شحن العملات وطرق الدفع.','Review coin top-ups and payment methods.',60,true),
('announcements_manage','الإعلانات الإدارية','Announcements','إنشاء الإعلانات ونشرها وإيقافها.','Create, publish and pause announcements.',70,false),
('app_settings_manage','إعدادات التطبيق','App settings','تغيير إعدادات التطبيق العامة والصيانة.','Change global app settings and maintenance.',80,true),
('audit_view','سجل العمليات','Audit log','عرض سجل العمليات الإدارية.','View administrative audit history.',90,true),
('role_management','إدارة رتب المشرفين','Staff roles','تعيين رتب الأعضاء والمشرفين.','Assign member and staff roles.',100,true)
on conflict(permission_key) do update set label_ar=excluded.label_ar,label_en=excluded.label_en,description_ar=excluded.description_ar,description_en=excluded.description_en,sort_order=excluded.sort_order,is_sensitive=excluded.is_sensitive;
alter table private.admin_permission_catalog enable row level security;
alter table private.user_admin_permissions enable row level security;
revoke all on private.admin_permission_catalog,private.user_admin_permissions from public,anon,authenticated;
grant usage on schema private to authenticated;
create or replace function private.has_admin_permission(p_permission text) returns boolean
language plpgsql stable security definer set search_path='pg_catalog','private' as $$
declare v_role text; v_allowed boolean;
begin
 if auth.uid() is null then return false; end if;
 v_role:=private.get_current_role();
 if v_role='super_admin' then return true; end if;
 if v_role<>'admin' then return false; end if;
 select allowed into v_allowed from private.user_admin_permissions where user_id=auth.uid() and permission_key=p_permission;
 return coalesce(v_allowed,true);
end; $$;
revoke all on function private.has_admin_permission(text) from public,anon;
grant execute on function private.has_admin_permission(text) to authenticated;
create or replace function public.get_my_admin_permissions() returns jsonb
language plpgsql stable security invoker set search_path='pg_catalog','private','public' as $$
declare v_role text;
begin
 v_role:=private.get_current_role();
 if v_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 return coalesce((select jsonb_object_agg(c.permission_key,case when v_role='super_admin' then true else coalesce(p.allowed,true) end)
 from private.admin_permission_catalog c left join private.user_admin_permissions p on p.permission_key=c.permission_key and p.user_id=auth.uid()),'{}'::jsonb);
end; $$;
revoke all on function public.get_my_admin_permissions() from public,anon;
grant execute on function public.get_my_admin_permissions() to authenticated;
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
revoke all on function public.admin_list_permission_assignments() from public,anon;
grant execute on function public.admin_list_permission_assignments() to authenticated;
create or replace function private.admin_set_user_permissions(target_user uuid,permission_values jsonb,change_reason text)
returns void language plpgsql security definer set search_path='pg_catalog','public','private' as $$
declare actor uuid:=auth.uid(); actor_role text; item record; v_value boolean;
begin
 actor_role:=private.get_current_role();
 if actor is null or actor_role<>'super_admin' then raise exception 'Not authorized'; end if;
 if target_user is null or target_user=actor then raise exception 'Cannot edit your own permission set'; end if;
 if not exists(select 1 from private.user_roles where user_id=target_user and role='admin') then raise exception 'Target must be an administrator'; end if;
 if change_reason is null or length(btrim(change_reason))<3 then raise exception 'A reason is required'; end if;
 if permission_values is null or jsonb_typeof(permission_values)<>'object' then raise exception 'Invalid permission payload'; end if;
 if exists(select 1 from jsonb_each(permission_values) e left join private.admin_permission_catalog c on c.permission_key=e.key where c.permission_key is null or jsonb_typeof(e.value)<>'boolean') then raise exception 'Unknown permission or invalid value'; end if;
 for item in select key,value from jsonb_each(permission_values) loop
  v_value:=(item.value #>> '{}')::boolean;
  if v_value then delete from private.user_admin_permissions where user_id=target_user and permission_key=item.key;
  else insert into private.user_admin_permissions(user_id,permission_key,allowed,updated_by,updated_at) values(target_user,item.key,false,actor,now())
   on conflict(user_id,permission_key) do update set allowed=false,updated_by=actor,updated_at=now();
  end if;
 end loop;
 perform private.record_admin_audit('admin_permissions_updated','admin',target_user::text,change_reason,null,permission_values,jsonb_build_object('source','admin_permission_matrix'));
end; $$;
revoke all on function private.admin_set_user_permissions(uuid,jsonb,text) from public,anon;
grant execute on function private.admin_set_user_permissions(uuid,jsonb,text) to authenticated;
create or replace function public.admin_set_user_permissions(p_user_id uuid,p_permissions jsonb,p_reason text)
returns void language sql security invoker set search_path='pg_catalog','private' as $$ select private.admin_set_user_permissions(p_user_id,p_permissions,p_reason); $$;
revoke all on function public.admin_set_user_permissions(uuid,jsonb,text) from public,anon;
grant execute on function public.admin_set_user_permissions(uuid,jsonb,text) to authenticated;

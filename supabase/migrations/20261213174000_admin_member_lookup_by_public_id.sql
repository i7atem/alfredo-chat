create or replace function public.admin_find_member_by_code(p_user_code text)
returns table(user_id uuid,user_code text,display_name text,role text,created_at timestamptz,support_level smallint,vip_level smallint)
language plpgsql stable security definer set search_path = '' as $$
begin
 if auth.uid() is null or not (private.get_current_role()='super_admin' or private.has_admin_permission('members_manage')) then raise exception 'Member management permission required'; end if;
 if p_user_code is null or btrim(p_user_code) !~ '^[0-9]{8}$' then raise exception 'A valid 8-digit member ID is required'; end if;
 return query
 select p.id,p.user_code::text,coalesce(p.display_name,'Member'),coalesce(r.role,'member'),p.created_at,p.support_level,p.vip_level
 from public.profiles p left join private.user_roles r on r.user_id=p.id
 where p.user_code=btrim(p_user_code) limit 1;
end; $$;
revoke all on function public.admin_find_member_by_code(text) from public,anon;
grant execute on function public.admin_find_member_by_code(text) to authenticated;

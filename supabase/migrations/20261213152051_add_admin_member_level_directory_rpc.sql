create or replace function private.admin_get_member_levels(p_user_ids uuid[])
returns table(user_id uuid,support_level smallint,vip_level smallint,is_support_assistant boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
 if auth.uid() is null or not (private.get_current_role() in ('super_admin','support') or private.has_admin_permission('members_manage')) then raise exception 'Member management permission required'; end if;
 if p_user_ids is null or cardinality(p_user_ids)>500 then raise exception 'Invalid member list'; end if;
 return query select p.id,p.support_level,p.vip_level,
 exists(select 1 from public.support_assistants sa where sa.user_id=p.id and sa.is_active)
 from public.profiles p where p.id=any(p_user_ids);
end $$;
revoke all on function private.admin_get_member_levels(uuid[]) from public,anon;
grant execute on function private.admin_get_member_levels(uuid[]) to authenticated;
create or replace function public.admin_get_member_levels(p_user_ids uuid[])
returns table(user_id uuid,support_level smallint,vip_level smallint,is_support_assistant boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.admin_get_member_levels(p_user_ids); $$;
revoke all on function public.admin_get_member_levels(uuid[]) from public,anon;
grant execute on function public.admin_get_member_levels(uuid[]) to authenticated;

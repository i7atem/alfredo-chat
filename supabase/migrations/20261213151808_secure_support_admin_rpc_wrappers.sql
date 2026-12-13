create or replace function private.admin_set_support_assistant(p_user_id uuid,p_enabled boolean,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_before jsonb; v_after jsonb;
begin
 if auth.uid() is null or private.get_current_role()<>'super_admin' then raise exception 'Only the system owner can manage Support Assistant'; end if;
 if p_user_id is null or p_user_id=auth.uid() then raise exception 'Invalid target account'; end if;
 if p_reason is null or char_length(btrim(p_reason))<3 or char_length(p_reason)>500 then raise exception 'A reason is required'; end if;
 if not exists(select 1 from public.profiles where id=p_user_id) then raise exception 'Member not found'; end if;
 select jsonb_build_object('is_support_assistant',exists(select 1 from public.support_assistants where user_id=p_user_id and is_active)) into v_before;
 if p_enabled then
  insert into public.support_assistants(user_id,granted_by,granted_at,is_active) values(p_user_id,auth.uid(),now(),true)
  on conflict(user_id) do update set granted_by=excluded.granted_by,granted_at=now(),is_active=true;
 else update public.support_assistants set is_active=false where user_id=p_user_id; end if;
 v_after:=jsonb_build_object('is_support_assistant',p_enabled);
 perform private.record_admin_audit(case when p_enabled then 'support_assistant_granted' else 'support_assistant_revoked' end,'member',p_user_id::text,btrim(p_reason),v_before,v_after,jsonb_build_object('source','support_control','actor_id',auth.uid()));
end $$;
revoke all on function private.admin_set_support_assistant(uuid,boolean,text) from public,anon;
grant execute on function private.admin_set_support_assistant(uuid,boolean,text) to authenticated;
create or replace function public.admin_set_support_assistant(p_user_id uuid,p_enabled boolean,p_reason text)
returns void language sql security invoker set search_path = '' as $$ select private.admin_set_support_assistant(p_user_id,p_enabled,p_reason); $$;
revoke all on function public.admin_set_support_assistant(uuid,boolean,text) from public,anon;
grant execute on function public.admin_set_support_assistant(uuid,boolean,text) to authenticated;

create or replace function private.list_support_assistants()
returns table(user_id uuid,user_code text,display_name text,avatar_url text,bio text,is_private boolean)
language sql stable security definer set search_path = '' as $$
 select p.id,p.user_code::text,coalesce(p.display_name,'Member'),
 case when p.private_profile then null else p.avatar_url end,
 case when p.private_profile then '' else coalesce(p.bio,'') end,p.private_profile
 from public.support_assistants sa join public.profiles p on p.id=sa.user_id
 where sa.is_active order by sa.granted_at asc;
$$;
revoke all on function private.list_support_assistants() from public,anon;
grant execute on function private.list_support_assistants() to authenticated;
create or replace function public.list_support_assistants()
returns table(user_id uuid,user_code text,display_name text,avatar_url text,bio text,is_private boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.list_support_assistants(); $$;
revoke all on function public.list_support_assistants() from public,anon;
grant execute on function public.list_support_assistants() to authenticated;

create or replace function private.admin_set_support_room(p_room_id uuid,p_enabled boolean,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_before jsonb; v_after jsonb;
begin
 if auth.uid() is null or private.get_current_role()<>'super_admin' then raise exception 'Only the system owner can designate official support rooms'; end if;
 if p_room_id is null then raise exception 'Room is required'; end if;
 if p_reason is null or char_length(btrim(p_reason))<3 or char_length(p_reason)>500 then raise exception 'A reason is required'; end if;
 select jsonb_build_object('is_support_room',is_support_room,'owner_id',owner_id,'status',status) into v_before from public.rooms where id=p_room_id for update;
 if not found then raise exception 'Room not found'; end if;
 update public.rooms set is_support_room=p_enabled,is_public=case when p_enabled then true else is_public end,updated_at=now() where id=p_room_id;
 v_after:=jsonb_build_object('is_support_room',p_enabled);
 perform private.record_admin_audit(case when p_enabled then 'support_room_designated' else 'support_room_undesignated' end,'room',p_room_id::text,btrim(p_reason),v_before,v_after,jsonb_build_object('source','support_control','actor_id',auth.uid()));
end $$;
revoke all on function private.admin_set_support_room(uuid,boolean,text) from public,anon;
grant execute on function private.admin_set_support_room(uuid,boolean,text) to authenticated;
create or replace function public.admin_set_support_room(p_room_id uuid,p_enabled boolean,p_reason text)
returns void language sql security invoker set search_path = '' as $$ select private.admin_set_support_room(p_room_id,p_enabled,p_reason); $$;
revoke all on function public.admin_set_support_room(uuid,boolean,text) from public,anon;
grant execute on function public.admin_set_support_room(uuid,boolean,text) to authenticated;

create or replace function private.admin_set_member_support_level(p_user_id uuid,p_level integer,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_before jsonb; v_after jsonb; v_level smallint;
begin
 if auth.uid() is null or private.get_current_role()<>'super_admin' then raise exception 'Only the system owner can change support levels'; end if;
 if p_user_id is null or p_level is null or p_level<0 or p_level>32767 then raise exception 'Invalid support level'; end if;
 if p_reason is null or char_length(btrim(p_reason))<3 or char_length(p_reason)>500 then raise exception 'A reason is required'; end if;
 select jsonb_build_object('support_level',support_level,'support_level_override',support_level_override) into v_before from public.profiles where id=p_user_id for update;
 if not found then raise exception 'Member not found'; end if;
 update public.profiles set support_level_override=nullif(p_level,0),
 support_level=case when p_level=0 then least(100,1+(support_points/2500)::integer) else p_level end,updated_at=now()
 where id=p_user_id returning support_level into v_level;
 v_after:=jsonb_build_object('support_level',v_level,'support_level_override',nullif(p_level,0),'automatic',p_level=0);
 perform private.record_admin_audit('member_support_level_changed','member',p_user_id::text,btrim(p_reason),v_before,v_after,jsonb_build_object('source','support_control','actor_id',auth.uid()));
end $$;
revoke all on function private.admin_set_member_support_level(uuid,integer,text) from public,anon;
grant execute on function private.admin_set_member_support_level(uuid,integer,text) to authenticated;
create or replace function public.admin_set_member_support_level(p_user_id uuid,p_level integer,p_reason text)
returns void language sql security invoker set search_path = '' as $$ select private.admin_set_member_support_level(p_user_id,p_level,p_reason); $$;
revoke all on function public.admin_set_member_support_level(uuid,integer,text) from public,anon;
grant execute on function public.admin_set_member_support_level(uuid,integer,text) to authenticated;

create or replace function private.admin_find_member_by_code(p_user_code text)
returns table(user_id uuid,user_code text,display_name text,role text,created_at timestamptz,support_level smallint,vip_level smallint)
language plpgsql stable security definer set search_path = '' as $$
begin
 if auth.uid() is null or not (private.get_current_role()='super_admin' or private.has_admin_permission('members_manage')) then raise exception 'Member management permission required'; end if;
 if p_user_code is null or btrim(p_user_code) !~ '^[0-9]{8}$' then raise exception 'A valid 8-digit member ID is required'; end if;
 return query select p.id,p.user_code::text,coalesce(p.display_name,'Member'),coalesce(r.role,'member'),p.created_at,p.support_level,p.vip_level
 from public.profiles p left join private.user_roles r on r.user_id=p.id where p.user_code=btrim(p_user_code) limit 1;
end $$;
revoke all on function private.admin_find_member_by_code(text) from public,anon;
grant execute on function private.admin_find_member_by_code(text) to authenticated;
create or replace function public.admin_find_member_by_code(p_user_code text)
returns table(user_id uuid,user_code text,display_name text,role text,created_at timestamptz,support_level smallint,vip_level smallint)
language sql stable security invoker set search_path = '' as $$ select * from private.admin_find_member_by_code(p_user_code); $$;
revoke all on function public.admin_find_member_by_code(text) from public,anon;
grant execute on function public.admin_find_member_by_code(text) to authenticated;

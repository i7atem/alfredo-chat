create or replace function private.set_user_ban(target_user uuid,should_ban boolean,ban_reason text,ban_expires_at timestamptz default null)
returns void language plpgsql security definer set search_path='pg_catalog','public','private' as $$
declare old_state jsonb; new_state jsonb;
begin
 if not private.has_admin_permission('members_manage') then raise exception 'Not authorized'; end if;
 if target_user is null or target_user=auth.uid() then raise exception 'Invalid target user'; end if;
 if exists(select 1 from private.user_roles where user_id=target_user and role='super_admin') then raise exception 'System owner cannot be restricted'; end if;
 if should_ban and char_length(coalesce(ban_reason,''))<3 then raise exception 'A reason is required'; end if;
 select jsonb_build_object('status',status,'reason',reason,'expires_at',expires_at) into old_state from public.user_restrictions where user_id=target_user for update;
 insert into public.user_restrictions(user_id,status,reason,expires_at,updated_by)
 values(target_user,case when should_ban then 'banned' else 'active' end,coalesce(ban_reason,''),case when should_ban then ban_expires_at else null end,auth.uid())
 on conflict(user_id) do update set status=excluded.status,reason=excluded.reason,expires_at=excluded.expires_at,updated_by=excluded.updated_by,updated_at=now();
 new_state:=jsonb_build_object('status',case when should_ban then 'banned' else 'active' end,'reason',coalesce(ban_reason,''),'expires_at',case when should_ban then ban_expires_at else null end);
 insert into public.moderation_actions(actor_id,target_user_id,action,reason,expires_at)
 values(auth.uid(),target_user,case when should_ban then 'ban' else 'unban' end,coalesce(ban_reason,''),case when should_ban then ban_expires_at else null end);
 perform private.record_admin_audit(case when should_ban then 'member_banned' else 'member_unbanned' end,'member',target_user::text,coalesce(ban_reason,'Unbanned'),old_state,new_state,jsonb_build_object('source','admin_panel'));
end; $$;
revoke all on function private.set_user_ban(uuid,boolean,text,timestamptz) from public,anon;
grant execute on function private.set_user_ban(uuid,boolean,text,timestamptz) to authenticated;

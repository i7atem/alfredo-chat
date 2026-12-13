create or replace function private.admin_moderate_community_content(p_content_type text,p_content_id uuid,p_action text,p_reason text default null)
returns void language plpgsql security definer set search_path='pg_catalog','public','private' as $$
declare v_before jsonb; v_after jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not private.has_admin_permission('content_manage') then raise exception 'Not authorized'; end if;
 if p_content_type not in ('post','comment') then raise exception 'Invalid content type'; end if;
 if p_action not in ('hide','restore','pin','unpin','delete') then raise exception 'Invalid action'; end if;
 if char_length(coalesce(p_reason,''))<3 then raise exception 'A reason is required'; end if;
 if p_content_type='post' then
  select jsonb_build_object('author_id',author_id,'is_hidden',is_hidden,'is_pinned',is_pinned,'body',left(body,250)) into v_before from public.posts where id=p_content_id for update;
  if not found then raise exception 'Post not found'; end if;
  if p_action in ('pin','unpin') then update public.posts set is_pinned=(p_action='pin'),updated_at=now() where id=p_content_id;
  elsif p_action='delete' then delete from public.posts where id=p_content_id;
  else update public.posts set is_hidden=(p_action='hide'),moderation_reason=case when p_action='hide' then p_reason else null end,moderated_by=case when p_action='hide' then auth.uid() else null end,moderated_at=case when p_action='hide' then now() else null end,updated_at=now() where id=p_content_id; end if;
  if p_action<>'delete' then select jsonb_build_object('author_id',author_id,'is_hidden',is_hidden,'is_pinned',is_pinned) into v_after from public.posts where id=p_content_id; end if;
 else
  select jsonb_build_object('author_id',author_id,'post_id',post_id,'is_hidden',is_hidden,'body',left(body,250)) into v_before from public.post_comments where id=p_content_id for update;
  if not found then raise exception 'Comment not found'; end if;
  if p_action in ('pin','unpin') then raise exception 'Pinning is available for posts only'; end if;
  if p_action='delete' then delete from public.post_comments where id=p_content_id;
  else update public.post_comments set is_hidden=(p_action='hide'),moderation_reason=case when p_action='hide' then p_reason else null end,moderated_by=case when p_action='hide' then auth.uid() else null end,moderated_at=case when p_action='hide' then now() else null end where id=p_content_id;
   select jsonb_build_object('author_id',author_id,'post_id',post_id,'is_hidden',is_hidden) into v_after from public.post_comments where id=p_content_id;
  end if;
 end if;
 perform private.record_admin_audit('community_'||p_content_type||'_'||p_action,p_content_type,p_content_id::text,p_reason,v_before,v_after,jsonb_build_object('moderator_id',auth.uid()));
end; $$;
revoke all on function private.admin_moderate_community_content(text,uuid,text,text) from public,anon;
grant execute on function private.admin_moderate_community_content(text,uuid,text,text) to authenticated;
create or replace function public.admin_moderate_community_content(p_content_type text,p_content_id uuid,p_action text,p_reason text default null)
returns void language sql security invoker set search_path='pg_catalog','public','private' as $$ select private.admin_moderate_community_content(p_content_type,p_content_id,p_action,p_reason); $$;
revoke all on function public.admin_moderate_community_content(text,uuid,text,text) from public,anon;
grant execute on function public.admin_moderate_community_content(text,uuid,text,text) to authenticated;
insert into private.user_admin_permissions(user_id,permission_key,allowed,updated_by)
select r.user_id,'content_manage',false,(select user_id from private.user_roles where role='super_admin' limit 1)
from private.user_roles r where r.role='admin'
on conflict(user_id,permission_key) do nothing;

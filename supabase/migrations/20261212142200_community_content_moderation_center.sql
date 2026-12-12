insert into private.admin_permission_catalog(permission_key,label_ar,label_en,description_ar,description_en,sort_order,is_sensitive)
values('content_manage','إدارة المنشورات والتعليقات','Community content moderation','إخفاء وإظهار وتثبيت وحذف المنشورات والتعليقات مع تسجيل السبب.','Hide, restore, pin and delete posts and comments with an audit reason.',110,false)
on conflict(permission_key) do update set label_ar=excluded.label_ar,label_en=excluded.label_en,description_ar=excluded.description_ar,description_en=excluded.description_en,sort_order=excluded.sort_order;
alter table public.posts add column if not exists is_hidden boolean not null default false, add column if not exists moderation_reason text, add column if not exists moderated_by uuid references auth.users(id) on delete set null, add column if not exists moderated_at timestamptz;
alter table public.post_comments add column if not exists is_hidden boolean not null default false, add column if not exists moderation_reason text, add column if not exists moderated_by uuid references auth.users(id) on delete set null, add column if not exists moderated_at timestamptz;
create index if not exists posts_moderation_feed_idx on public.posts(is_hidden,is_pinned desc,created_at desc);
create index if not exists post_comments_moderation_idx on public.post_comments(post_id,is_hidden,created_at desc);
drop policy if exists community_posts_visibility_guard on public.posts;
create policy community_posts_visibility_guard on public.posts as restrictive for select to authenticated using (author_id=(select auth.uid()) or is_hidden=false or private.has_admin_permission('content_manage'));
drop policy if exists community_comments_visibility_guard on public.post_comments;
create policy community_comments_visibility_guard on public.post_comments as restrictive for select to authenticated using (author_id=(select auth.uid()) or is_hidden=false or private.has_admin_permission('content_manage'));
drop policy if exists community_posts_delete_guard on public.posts;
create policy community_posts_delete_guard on public.posts as restrictive for delete to authenticated using (private.get_current_role()<>'admin' or author_id=(select auth.uid()) or private.has_admin_permission('content_manage'));
drop policy if exists community_comments_delete_guard on public.post_comments;
create policy community_comments_delete_guard on public.post_comments as restrictive for delete to authenticated using (private.get_current_role()<>'admin' or author_id=(select auth.uid()) or private.has_admin_permission('content_manage'));
create or replace function public.admin_moderate_community_content(p_content_type text,p_content_id uuid,p_action text,p_reason text default null)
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
revoke all on function public.admin_moderate_community_content(text,uuid,text,text) from public,anon;
grant execute on function public.admin_moderate_community_content(text,uuid,text,text) to authenticated;

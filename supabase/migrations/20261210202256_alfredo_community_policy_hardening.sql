drop policy if exists "Admins manage official banners" on public.community_banners;
drop policy if exists "Members publish their own event banners" on public.community_banners;
drop policy if exists "Published banners and own submissions are visible" on public.community_banners;
create policy "Community banners visible to active members" on public.community_banners
for select to authenticated
using (not private.is_user_banned((select auth.uid())) and (status='published' or creator_id=(select auth.uid()) or private.has_any_role(array['admin','super_admin'])));
create policy "Community banners inserted by members or admins" on public.community_banners
for insert to authenticated
with check (not private.is_user_banned((select auth.uid())) and (private.has_any_role(array['admin','super_admin']) or (creator_id=(select auth.uid()) and banner_type='member_event' and status='published' and approved_by is null)));
create policy "Admins update community banners" on public.community_banners for update to authenticated
using (private.has_any_role(array['admin','super_admin'])) with check (private.has_any_role(array['admin','super_admin']));
create policy "Admins delete community banners" on public.community_banners for delete to authenticated
using (private.has_any_role(array['admin','super_admin']));

create or replace function public.respond_message_request(p_request_id uuid, p_accept boolean)
returns uuid language plpgsql security definer set search_path=pg_catalog,public,private
as $$
declare v_request public.message_requests%rowtype; v_conversation uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_request from public.message_requests where id=p_request_id for update;
  if not found or v_request.recipient_id <> auth.uid() then raise exception 'Request not found'; end if;
  if v_request.status <> 'pending' then raise exception 'Request already handled'; end if;
  if exists(select 1 from public.user_blocks b where (b.blocker_id=v_request.sender_id and b.blocked_id=v_request.recipient_id) or (b.blocker_id=v_request.recipient_id and b.blocked_id=v_request.sender_id)) then
    update public.message_requests set status='rejected',responded_at=now() where id=p_request_id;
    return null;
  end if;
  update public.message_requests set status=case when p_accept then 'accepted' else 'rejected' end,responded_at=now() where id=p_request_id;
  if p_accept then v_conversation:=private.create_direct_conversation(v_request.sender_id); return v_conversation; end if;
  return null;
end;
$$;
revoke all on function public.respond_message_request(uuid,boolean) from public,anon;
grant execute on function public.respond_message_request(uuid,boolean) to authenticated;

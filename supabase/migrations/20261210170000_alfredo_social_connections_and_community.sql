-- Social connections, private-message consent, profile feed and community event banners.
create table if not exists public.user_follows (
  follower_id uuid not null references auth.users(id) on delete cascade,
  followed_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followed_id),
  constraint user_follows_not_self check (follower_id <> followed_id)
);
create index if not exists user_follows_followed_idx on public.user_follows(followed_id, created_at desc);
alter table public.user_follows enable row level security;
drop policy if exists "Users can view follow relationships" on public.user_follows;
create policy "Users can view follow relationships" on public.user_follows for select to authenticated using (true);
drop policy if exists "Users follow as themselves" on public.user_follows;
create policy "Users follow as themselves" on public.user_follows for insert to authenticated with check (follower_id = (select auth.uid()));
drop policy if exists "Users unfollow as themselves" on public.user_follows;
create policy "Users unfollow as themselves" on public.user_follows for delete to authenticated using (follower_id = (select auth.uid()));
grant select, insert, delete on public.user_follows to authenticated;

create table if not exists public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint user_blocks_not_self check (blocker_id <> blocked_id)
);
alter table public.user_blocks enable row level security;
drop policy if exists "Users view their own blocks" on public.user_blocks;
create policy "Users view their own blocks" on public.user_blocks for select to authenticated using (blocker_id = (select auth.uid()));
drop policy if exists "Users block others" on public.user_blocks;
create policy "Users block others" on public.user_blocks for insert to authenticated with check (blocker_id = (select auth.uid()));
drop policy if exists "Users unblock others" on public.user_blocks;
create policy "Users unblock others" on public.user_blocks for delete to authenticated using (blocker_id = (select auth.uid()));
grant select, insert, delete on public.user_blocks to authenticated;

create table if not exists public.message_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  message text not null default '',
  status text not null default 'pending' check (status in ('pending','accepted','rejected','cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint message_requests_not_self check (sender_id <> recipient_id),
  constraint message_requests_message_length check (char_length(message) <= 500)
);
create unique index if not exists message_requests_one_active_pair
on public.message_requests (least(sender_id,recipient_id), greatest(sender_id,recipient_id))
where status in ('pending','accepted');
create index if not exists message_requests_recipient_pending_idx
on public.message_requests(recipient_id, created_at desc) where status='pending';
alter table public.message_requests enable row level security;
drop policy if exists "Participants view message requests" on public.message_requests;
create policy "Participants view message requests" on public.message_requests for select to authenticated
using (sender_id = (select auth.uid()) or recipient_id = (select auth.uid()));
grant select on public.message_requests to authenticated;

create or replace function public.send_message_request(p_recipient_id uuid, p_message text default '')
returns uuid language plpgsql security definer
set search_path = pg_catalog, public, private
as $$
declare v_id uuid; v_sender uuid := auth.uid();
begin
  if v_sender is null then raise exception 'Authentication required'; end if;
  if p_recipient_id is null or p_recipient_id = v_sender then raise exception 'Invalid recipient'; end if;
  if private.is_user_banned(v_sender) then raise exception 'Account restricted'; end if;
  if exists(select 1 from public.user_blocks b where (b.blocker_id=v_sender and b.blocked_id=p_recipient_id) or (b.blocker_id=p_recipient_id and b.blocked_id=v_sender)) then raise exception 'Messaging unavailable'; end if;
  if exists(select 1 from public.message_requests r where least(r.sender_id,r.recipient_id)=least(v_sender,p_recipient_id) and greatest(r.sender_id,r.recipient_id)=greatest(v_sender,p_recipient_id) and r.status='accepted') then raise exception 'Message request already accepted'; end if;
  insert into public.message_requests(sender_id,recipient_id,message) values(v_sender,p_recipient_id,left(coalesce(p_message,''),500)) returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'A request already exists for this member';
end;
$$;
revoke all on function public.send_message_request(uuid,text) from public, anon;
grant execute on function public.send_message_request(uuid,text) to authenticated;

create or replace function public.respond_message_request(p_request_id uuid, p_accept boolean)
returns uuid language plpgsql security definer
set search_path = pg_catalog, public, private
as $$
declare v_request public.message_requests%rowtype; v_conversation uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_request from public.message_requests where id=p_request_id for update;
  if not found or v_request.recipient_id <> auth.uid() then raise exception 'Request not found'; end if;
  if v_request.status <> 'pending' then raise exception 'Request already handled'; end if;
  if exists(select 1 from public.user_blocks b where (b.blocker_id=v_request.sender_id and b.blocked_id=v_request.recipient_id) or (b.blocker_id=v_request.recipient_id and b.blocked_id=v_request.sender_id)) then
    update public.message_requests set status='rejected',responded_at=now() where id=p_request_id;
    raise exception 'Messaging unavailable';
  end if;
  update public.message_requests set status=case when p_accept then 'accepted' else 'rejected' end, responded_at=now() where id=p_request_id;
  if p_accept then v_conversation := private.create_direct_conversation(v_request.sender_id); return v_conversation; end if;
  return null;
end;
$$;
revoke all on function public.respond_message_request(uuid,boolean) from public, anon;
grant execute on function public.respond_message_request(uuid,boolean) to authenticated;

create or replace function private.create_direct_conversation(other_user_id uuid)
returns uuid language plpgsql security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare existing_id uuid; new_id uuid; current_id uuid:=auth.uid();
begin
 if current_id is null then raise exception 'Authentication required'; end if;
 if other_user_id is null or other_user_id=current_id then raise exception 'Invalid conversation participant'; end if;
 if not exists(select 1 from auth.users where id=other_user_id) then raise exception 'User not found'; end if;
 if private.is_user_banned(current_id) or private.is_user_banned(other_user_id) then raise exception 'Account restricted'; end if;
 if exists(select 1 from public.user_blocks b where (b.blocker_id=current_id and b.blocked_id=other_user_id) or (b.blocker_id=other_user_id and b.blocked_id=current_id)) then raise exception 'Messaging unavailable'; end if;
 select c.id into existing_id from public.conversations c
 join public.conversation_members a on a.conversation_id=c.id and a.user_id=current_id
 join public.conversation_members b on b.conversation_id=c.id and b.user_id=other_user_id
 where c.is_group=false and (select count(*) from public.conversation_members x where x.conversation_id=c.id)=2 limit 1;
 if existing_id is not null then return existing_id; end if;
 if not exists(select 1 from public.message_requests r where least(r.sender_id,r.recipient_id)=least(current_id,other_user_id) and greatest(r.sender_id,r.recipient_id)=greatest(current_id,other_user_id) and r.status='accepted') then raise exception 'Message request must be accepted first'; end if;
 insert into public.conversations(is_group,created_by) values(false,current_id) returning id into new_id;
 insert into public.conversation_members(conversation_id,user_id) values(new_id,current_id),(new_id,other_user_id);
 return new_id;
end;
$function$;
revoke all on function private.create_direct_conversation(uuid) from public, anon, authenticated;
grant execute on function private.create_direct_conversation(uuid) to authenticated;

create or replace function public.create_direct_conversation(p_other_user_id uuid)
returns uuid language sql security definer
set search_path to 'pg_catalog','public','private'
as $function$ select private.create_direct_conversation(p_other_user_id); $function$;
revoke all on function public.create_direct_conversation(uuid) from public, anon;
grant execute on function public.create_direct_conversation(uuid) to authenticated;

alter table public.posts add column if not exists is_pinned boolean not null default false;
create index if not exists posts_author_pinned_created_idx on public.posts(author_id,is_pinned desc,created_at desc);

create table if not exists public.community_banners (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references auth.users(id) on delete cascade,
  banner_type text not null check (banner_type in ('official','member_event')),
  title text not null check (char_length(title) between 2 and 100),
  caption text not null default '' check (char_length(caption) <= 1000),
  image_url text not null,
  event_at timestamptz,
  venue text not null default '' check (char_length(venue) <= 160),
  status text not null default 'published' check (status in ('pending','published','rejected','archived')),
  approved_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint community_banner_image_required check (char_length(image_url)>8),
  constraint community_member_event_requires_date check (banner_type <> 'member_event' or event_at is not null)
);
create index if not exists community_banners_feed_idx on public.community_banners(status,created_at desc);
alter table public.community_banners enable row level security;
drop policy if exists "Published banners and own submissions are visible" on public.community_banners;
create policy "Published banners and own submissions are visible" on public.community_banners for select to authenticated
using (status='published' or creator_id=(select auth.uid()) or private.has_any_role(array['admin','super_admin']));
drop policy if exists "Members publish their own event banners" on public.community_banners;
create policy "Members publish their own event banners" on public.community_banners for insert to authenticated
with check (creator_id=(select auth.uid()) and banner_type='member_event' and status='published' and approved_by is null);
drop policy if exists "Admins manage official banners" on public.community_banners;
create policy "Admins manage official banners" on public.community_banners for all to authenticated
using (private.has_any_role(array['admin','super_admin']))
with check (private.has_any_role(array['admin','super_admin']));
grant select, insert, update, delete on public.community_banners to authenticated;

alter table public.user_reports add column if not exists community_banner_id uuid references public.community_banners(id) on delete cascade;
alter table public.user_reports drop constraint if exists user_reports_target_check;
alter table public.user_reports add constraint user_reports_exactly_one_target
check (num_nonnulls(target_user_id,room_id,post_id,community_banner_id)=1);

create or replace function public.set_post_pinned(p_post_id uuid, p_pinned boolean)
returns void language plpgsql security definer
set search_path=pg_catalog,public,private
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update public.posts set is_pinned=p_pinned,updated_at=now() where id=p_post_id and author_id=auth.uid();
  if not found then raise exception 'Post not found or not yours'; end if;
end;
$$;
revoke all on function public.set_post_pinned(uuid,boolean) from public,anon;
grant execute on function public.set_post_pinned(uuid,boolean) to authenticated;

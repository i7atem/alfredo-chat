
-- Additive agency expansion. Existing agency, wallet and chat data remain intact.
alter table public.agencies
  add column if not exists avatar_url text,
  add column if not exists background_url text,
  add column if not exists bio text not null default '';

create table if not exists public.agency_team_roles (
  id uuid primary key default gen_random_uuid(),
  agency_id uuid not null references public.agencies(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('assistant','moderator')),
  is_active boolean not null default true,
  appointed_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(agency_id,user_id)
);
create index if not exists agency_team_roles_user_idx on public.agency_team_roles(user_id,is_active);
create index if not exists agency_team_roles_agency_idx on public.agency_team_roles(agency_id,role,is_active);

create table if not exists public.agency_team_invitations (
  id uuid primary key default gen_random_uuid(),
  agency_id uuid not null references public.agencies(id) on delete cascade,
  target_user_id uuid not null references auth.users(id) on delete cascade,
  invited_by uuid not null references auth.users(id),
  role text not null check(role in ('assistant','moderator')),
  room_id uuid not null references public.rooms(id) on delete cascade,
  status text not null default 'pending' check(status in ('pending','accepted','rejected','cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz
);
create index if not exists agency_team_invites_target_idx on public.agency_team_invitations(target_user_id,status,created_at desc);

create table if not exists public.agency_exit_requests (
  id uuid primary key default gen_random_uuid(),
  agency_id uuid not null references public.agencies(id) on delete cascade,
  host_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled')),
  requested_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by uuid references auth.users(id),
  rejection_reason text not null default ''
);
create unique index if not exists agency_exit_one_pending_per_host
  on public.agency_exit_requests(host_id) where status='pending';

create table if not exists public.agency_ads (
  id uuid primary key default gen_random_uuid(),
  agency_id uuid not null references public.agencies(id) on delete cascade,
  advertiser_id uuid not null references auth.users(id),
  body text not null check(char_length(btrim(body)) between 1 and 500),
  status text not null default 'published' check(status in ('published','suspended','removed')),
  is_pinned boolean not null default false,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '24 hours'),
  suspended_at timestamptz,
  suspended_by uuid references auth.users(id),
  suspension_reason text not null default ''
);
create index if not exists agency_ads_active_idx on public.agency_ads(status,expires_at desc,created_at desc);
create index if not exists agency_ads_agency_idx on public.agency_ads(agency_id,created_at desc);

create table if not exists public.agency_ad_reports (
  id uuid primary key default gen_random_uuid(),
  ad_id uuid not null references public.agency_ads(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check(char_length(btrim(reason)) between 2 and 300),
  status text not null default 'pending' check(status in ('pending','reviewed','dismissed','actioned')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  unique(ad_id,reporter_id)
);
create index if not exists agency_ad_reports_queue_idx on public.agency_ad_reports(status,created_at desc);

alter table public.agency_team_roles enable row level security;
alter table public.agency_team_invitations enable row level security;
alter table public.agency_exit_requests enable row level security;
alter table public.agency_ads enable row level security;
alter table public.agency_ad_reports enable row level security;
revoke all on public.agency_team_roles,public.agency_team_invitations,public.agency_exit_requests,public.agency_ads,public.agency_ad_reports from anon,authenticated;
grant select on public.agency_team_roles,public.agency_team_invitations,public.agency_exit_requests,public.agency_ads,public.agency_ad_reports to authenticated;

drop policy if exists agency_team_roles_read_related on public.agency_team_roles;
create policy agency_team_roles_read_related on public.agency_team_roles for select to authenticated using (
  user_id=auth.uid() or exists(select 1 from public.agencies a where a.id=agency_id and a.owner_id=auth.uid())
  or exists(select 1 from public.agency_team_roles r where r.agency_id=agency_team_roles.agency_id and r.user_id=auth.uid() and r.role='assistant' and r.is_active)
  or private.has_admin_permission('agencies_manage')
);
drop policy if exists agency_invites_read_related on public.agency_team_invitations;
create policy agency_invites_read_related on public.agency_team_invitations for select to authenticated using (
 target_user_id=auth.uid() or invited_by=auth.uid() or private.has_admin_permission('agencies_manage')
);
drop policy if exists agency_exit_read_related on public.agency_exit_requests;
create policy agency_exit_read_related on public.agency_exit_requests for select to authenticated using (
 host_id=auth.uid() or exists(select 1 from public.agencies a where a.id=agency_id and a.owner_id=auth.uid())
 or exists(select 1 from public.agency_team_roles r where r.agency_id=agency_exit_requests.agency_id and r.user_id=auth.uid() and r.role='assistant' and r.is_active)
 or private.has_admin_permission('agencies_manage')
);
drop policy if exists agency_ads_public_active_read on public.agency_ads;
create policy agency_ads_public_active_read on public.agency_ads for select to authenticated using (
 (status='published' and expires_at>now()) or advertiser_id=auth.uid() or private.has_admin_permission('agencies_manage')
);
drop policy if exists agency_ad_reports_admin_read on public.agency_ad_reports;
create policy agency_ad_reports_admin_read on public.agency_ad_reports for select to authenticated using (
 reporter_id=auth.uid() or private.has_admin_permission('agencies_manage')
);

insert into public.app_settings(key,value)
values('agency_ad_price_coins',jsonb_build_object('amount',100))
on conflict(key) do nothing;

create or replace function private.agency_can_manage_membership(p_agency uuid,p_user uuid)
returns boolean language sql stable security definer set search_path='pg_catalog','public'
as $$
 select exists(select 1 from public.agencies a where a.id=p_agency and a.owner_id=p_user and a.status='active')
 or exists(select 1 from public.agency_team_roles r where r.agency_id=p_agency and r.user_id=p_user and r.role='assistant' and r.is_active);
$$;

create or replace function private.decide_agency_membership(p_membership_id uuid,p_approve boolean)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_user uuid:=auth.uid(); v_member public.agency_memberships%rowtype; v_chat uuid; v_agency_name text;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select m.* into v_member from public.agency_memberships m
 where m.id=p_membership_id and private.agency_can_manage_membership(m.agency_id,v_user) for update;
 if not found or v_member.status<>'pending' then raise exception 'Pending membership request not found'; end if;
 if p_approve then
   if exists(select 1 from public.agency_memberships where host_id=v_member.host_id and status='active') then raise exception 'Host already belongs to an agency'; end if;
   select id,name into v_chat,v_agency_name from public.conversations c join public.agencies a on a.id=c.agency_id where a.id=v_member.agency_id;
   if v_chat is null then raise exception 'Agency chat is unavailable'; end if;
   update public.agency_memberships set status='active',reviewed_at=now() where id=v_member.id;
   insert into public.conversation_members(conversation_id,user_id) values(v_chat,v_member.host_id) on conflict do nothing;
 else
   update public.agency_memberships set status='rejected',reviewed_at=now() where id=v_member.id;
 end if;
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 values(v_member.host_id,v_user,'agency_membership_result',case when p_approve then 'تمت الموافقة' else 'تم الرفض' end,
 case when p_approve then 'تمت الموافقة على طلب انضمامك للوكالة.' else 'تم رفض طلب انضمامك للوكالة.' end,v_member.id);
end $$;

create or replace function public.cancel_agency_membership_request(p_membership_id uuid)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
 delete from public.agency_memberships where id=p_membership_id and host_id=auth.uid() and status='pending';
 if not found then raise exception 'Pending request not found'; end if;
end $$;

create or replace function public.request_agency_exit()
returns uuid language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v_agency uuid; v_id uuid;
begin
 select agency_id into v_agency from public.agency_memberships where host_id=auth.uid() and status='active' limit 1;
 if v_agency is null then raise exception 'You are not an active agency host'; end if;
 insert into public.agency_exit_requests(agency_id,host_id) values(v_agency,auth.uid()) returning id into v_id;
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select a.owner_id,auth.uid(),'agency_exit_request','طلب خروج من الوكالة','أحد المضيفين طلب الخروج من الوكالة.',v_id from public.agencies a where a.id=v_agency;
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select r.user_id,auth.uid(),'agency_exit_request','طلب خروج من الوكالة','أحد المضيفين طلب الخروج من الوكالة.',v_id
 from public.agency_team_roles r where r.agency_id=v_agency and r.role='assistant' and r.is_active;
 return v_id;
end $$;

create or replace function public.decide_agency_exit(p_request_id uuid,p_approve boolean,p_reason text default '')
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_req public.agency_exit_requests%rowtype; v_chat uuid;
begin
 select * into v_req from public.agency_exit_requests where id=p_request_id for update;
 if not found or v_req.status<>'pending' or not private.agency_can_manage_membership(v_req.agency_id,auth.uid()) then raise exception 'Pending exit request not found or not authorized'; end if;
 update public.agency_exit_requests set status=case when p_approve then 'approved' else 'rejected' end,
   decided_at=now(),decided_by=auth.uid(),rejection_reason=case when p_approve then '' else left(btrim(coalesce(p_reason,'')),300) end
 where id=p_request_id;
 if p_approve then
   update public.agency_memberships set status='removed',reviewed_at=now() where agency_id=v_req.agency_id and host_id=v_req.host_id and status='active';
   select id into v_chat from public.conversations where agency_id=v_req.agency_id;
   delete from public.conversation_members where conversation_id=v_chat and user_id=v_req.host_id;
   update public.agency_team_roles set is_active=false,updated_at=now() where agency_id=v_req.agency_id and user_id=v_req.host_id;
 end if;
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 values(v_req.host_id,auth.uid(),'agency_exit_result',case when p_approve then 'تمت الموافقة' else 'تم الرفض' end,
 case when p_approve then 'تمت الموافقة على طلب خروجك من الوكالة.' else 'تم رفض طلب خروجك من الوكالة.' end,v_req.id);
end $$;

create or replace function public.cancel_agency_exit_request(p_request_id uuid)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
 update public.agency_exit_requests set status='cancelled',decided_at=now()
 where id=p_request_id and host_id=auth.uid() and status='pending';
 if not found then raise exception 'Pending exit request not found'; end if;
end $$;

create or replace function public.invite_agency_team_role(p_agency_id uuid,p_target_user_id uuid,p_role text,p_room_id uuid)
returns uuid language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v_actor uuid:=auth.uid(); v_owner boolean; v_actor_role text; v_id uuid; v_conv uuid; v_room_owner uuid;
begin
 select exists(select 1 from public.agencies where id=p_agency_id and owner_id=v_actor) into v_owner;
 select role into v_actor_role from public.agency_team_roles where agency_id=p_agency_id and user_id=v_actor and is_active;
 if not v_owner and v_actor_role is null then raise exception 'Agency team permission required'; end if;
 if p_role not in ('assistant','moderator') then raise exception 'Invalid team role'; end if;
 if not v_owner and (v_actor_role<>'assistant' or p_role<>'moderator') then raise exception 'Assistants can appoint moderators only'; end if;
 if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=p_target_user_id) then raise exception 'Target member must be present in the room'; end if;
 if exists(select 1 from public.agency_team_roles where agency_id=p_agency_id and user_id=p_target_user_id and is_active) then raise exception 'Member already has an agency rank'; end if;
 insert into public.agency_team_invitations(agency_id,target_user_id,invited_by,role,room_id)
 values(p_agency_id,p_target_user_id,v_actor,p_role,p_room_id) returning id into v_id;
 select c.id into v_conv from public.conversations c
 join public.conversation_members cm on cm.conversation_id=c.id
 where c.is_group=false and cm.user_id=v_actor
 and exists(select 1 from public.conversation_members cm2 where cm2.conversation_id=c.id and cm2.user_id=p_target_user_id)
 limit 1;
 if v_conv is null then
   insert into public.conversations(is_group,title,created_by) values(false,'دعوة رتبة وكالة',v_actor) returning id into v_conv;
   insert into public.conversation_members(conversation_id,user_id) values(v_conv,v_actor),(v_conv,p_target_user_id);
 end if;
 insert into public.messages(conversation_id,sender_id,body,message_type)
 values(v_conv,v_actor,'دعوة للانضمام إلى فريق الوكالة كـ '||case when p_role='assistant' then 'مساعد' else 'مشرف' end||'. افتح الدعوة لقبولها أو رفضها.','system');
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 values(p_target_user_id,v_actor,'agency_team_invitation','دعوة رتبة وكالة','لديك دعوة جديدة للانضمام إلى فريق وكالة.',v_id);
 return v_id;
end $$;

create or replace function public.respond_agency_team_invitation(p_invitation_id uuid,p_accept boolean)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v public.agency_team_invitations%rowtype;
begin
 select * into v from public.agency_team_invitations where id=p_invitation_id and target_user_id=auth.uid() for update;
 if not found or v.status<>'pending' then raise exception 'Pending invitation not found'; end if;
 update public.agency_team_invitations set status=case when p_accept then 'accepted' else 'rejected' end,responded_at=now() where id=v.id;
 if p_accept then
   insert into public.agency_team_roles(agency_id,user_id,role,appointed_by)
   values(v.agency_id,v.target_user_id,v.role,v.invited_by)
   on conflict(agency_id,user_id) do update set role=excluded.role,is_active=true,appointed_by=excluded.appointed_by,updated_at=now();
 end if;
end $$;

create or replace function public.set_agency_team_role(p_agency_id uuid,p_target_user_id uuid,p_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
 if not exists(select 1 from public.agencies where id=p_agency_id and owner_id=auth.uid()) then raise exception 'Only the agent can change ranks'; end if;
 if p_role not in ('assistant','moderator','member') then raise exception 'Invalid rank'; end if;
 if p_role='member' then
   update public.agency_team_roles set is_active=false,updated_at=now() where agency_id=p_agency_id and user_id=p_target_user_id;
 else
   insert into public.agency_team_roles(agency_id,user_id,role,appointed_by)
   values(p_agency_id,p_target_user_id,p_role,auth.uid())
   on conflict(agency_id,user_id) do update set role=excluded.role,is_active=true,appointed_by=excluded.appointed_by,updated_at=now();
 end if;
 insert into public.notifications(user_id,actor_id,notification_type,title,body)
 values(p_target_user_id,auth.uid(),'agency_team_rank_changed','تغيير رتبة الوكالة','تم تحديث رتبتك داخل الوكالة.');
end $$;

create or replace function public.create_agency_ad(p_body text)
returns uuid language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v_agency uuid; v_price bigint; v_balance bigint; v_ad uuid;
begin
 if char_length(btrim(coalesce(p_body,''))) not between 1 and 500 then raise exception 'Ad text must be 1 to 500 characters'; end if;
 select id into v_agency from public.agencies where owner_id=auth.uid() and status='active';
 if v_agency is null then raise exception 'Active agency required'; end if;
 select coalesce((value->>'amount')::bigint,100) into v_price from public.app_settings where key='agency_ad_price_coins';
 v_price:=coalesce(v_price,100);
 select balance into v_balance from public.wallet_accounts where user_id=auth.uid() for update;
 if coalesce(v_balance,0)<v_price then raise exception 'Insufficient coins'; end if;
 update public.wallet_accounts set balance=balance-v_price,updated_at=now() where user_id=auth.uid();
 insert into public.wallet_transactions(user_id,amount,transaction_type,description)
 values(auth.uid(),-v_price,'agency_ad_publish','نشر إعلان وكالة لمدة 24 ساعة');
 insert into public.agency_ads(agency_id,advertiser_id,body) values(v_agency,auth.uid(),btrim(p_body)) returning id into v_ad;
 return v_ad;
end $$;

create or replace function public.update_agency_ad(p_ad_id uuid,p_body text,p_is_pinned boolean default false)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
 if char_length(btrim(coalesce(p_body,''))) not between 1 and 500 then raise exception 'Ad text must be 1 to 500 characters'; end if;
 update public.agency_ads set body=btrim(p_body),is_pinned=p_is_pinned
 where id=p_ad_id and advertiser_id=auth.uid() and status='published' and expires_at>now();
 if not found then raise exception 'Active agency ad not found'; end if;
end $$;

create or replace function public.delete_agency_ad(p_ad_id uuid)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
 update public.agency_ads set status='removed' where id=p_ad_id and advertiser_id=auth.uid() and status='published';
 if not found then raise exception 'Agency ad not found'; end if;
end $$;

create or replace function public.report_agency_ad(p_ad_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v_id uuid;
begin
 insert into public.agency_ad_reports(ad_id,reporter_id,reason)
 select p_ad_id,auth.uid(),btrim(p_reason) where exists(select 1 from public.agency_ads where id=p_ad_id and status='published' and expires_at>now())
 returning id into v_id;
 if v_id is null then raise exception 'Active ad not found'; end if;
 return v_id;
exception when unique_violation then raise exception 'You already reported this ad';
end $$;

create or replace function public.set_agency_ad_price(p_amount bigint)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
begin
 if not private.has_admin_permission('agencies_manage') then raise exception 'Agency management permission required'; end if;
 if p_amount<0 or p_amount>100000000 then raise exception 'Invalid ad price'; end if;
 insert into public.app_settings(key,value,updated_by,updated_at)
 values('agency_ad_price_coins',jsonb_build_object('amount',p_amount),auth.uid(),now())
 on conflict(key) do update set value=excluded.value,updated_by=excluded.updated_by,updated_at=now();
end $$;

create or replace function public.moderate_agency_ad(p_ad_id uuid,p_action text,p_reason text default '')
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_ad public.agency_ads%rowtype;
begin
 if not private.has_admin_permission('agencies_manage') then raise exception 'Agency management permission required'; end if;
 select * into v_ad from public.agency_ads where id=p_ad_id for update;
 if not found then raise exception 'Ad not found'; end if;
 if p_action not in ('suspend','remove','restore') then raise exception 'Invalid action'; end if;
 update public.agency_ads set status=case p_action when 'suspend' then 'suspended' when 'remove' then 'removed' else 'published' end,
 suspended_at=case when p_action='suspend' then now() else null end,
 suspended_by=case when p_action='suspend' then auth.uid() else null end,
 suspension_reason=case when p_action='suspend' then left(btrim(p_reason),500) else '' end
 where id=p_ad_id;
 if p_action in ('suspend','remove') then
   insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description)
   values(v_ad.advertiser_id,0,'agency_ad_confiscated',v_ad.id,'مصادرة تكلفة إعلان مخالف (العملات غير مستردة)');
 end if;
end $$;

revoke all on function private.agency_can_manage_membership(uuid,uuid) from public,anon,authenticated;
revoke all on function private.decide_agency_membership(uuid,boolean) from public,anon,authenticated;
revoke all on function public.cancel_agency_membership_request(uuid),public.request_agency_exit(),public.decide_agency_exit(uuid,boolean,text),public.cancel_agency_exit_request(uuid),public.invite_agency_team_role(uuid,uuid,text,uuid),public.respond_agency_team_invitation(uuid,boolean),public.set_agency_team_role(uuid,uuid,text),public.create_agency_ad(text),public.update_agency_ad(uuid,text,boolean),public.delete_agency_ad(uuid),public.report_agency_ad(uuid,text),public.set_agency_ad_price(bigint),public.moderate_agency_ad(uuid,text,text) from public,anon;
grant execute on function public.cancel_agency_membership_request(uuid),public.request_agency_exit(),public.decide_agency_exit(uuid,boolean,text),public.cancel_agency_exit_request(uuid),public.invite_agency_team_role(uuid,uuid,text,uuid),public.respond_agency_team_invitation(uuid,boolean),public.set_agency_team_role(uuid,uuid,text),public.create_agency_ad(text),public.update_agency_ad(uuid,text,boolean),public.delete_agency_ad(uuid),public.report_agency_ad(uuid,text),public.set_agency_ad_price(bigint),public.moderate_agency_ad(uuid,text,text) to authenticated;

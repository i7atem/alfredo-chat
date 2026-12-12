-- Agency onboarding, host membership requests and private agency group chat.
-- Additive only: preserves existing account roles, direct messaging and wallet logic.

create table if not exists public.agency_applications (
  id uuid primary key default gen_random_uuid(),
  applicant_id uuid not null references auth.users(id) on delete cascade,
  agency_name text not null check (char_length(btrim(agency_name)) between 2 and 80),
  phone_e164 text not null check (char_length(phone_e164) between 7 and 20),
  id_document_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected','withdrawn')),
  review_note text not null default '',
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists agency_applications_one_pending_per_user
  on public.agency_applications(applicant_id) where status='pending';
create index if not exists agency_applications_review_queue_idx
  on public.agency_applications(status,created_at desc);

create table if not exists public.agencies (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 2 and 80),
  phone_e164 text not null,
  application_id uuid not null unique references public.agency_applications(id) on delete restrict,
  status text not null default 'active' check (status in ('active','suspended','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists agencies_status_created_idx on public.agencies(status,created_at desc);

create table if not exists public.agency_memberships (
  id uuid primary key default gen_random_uuid(),
  agency_id uuid not null references public.agencies(id) on delete cascade,
  host_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','active','rejected','removed')),
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  unique (agency_id,host_id)
);
create unique index if not exists agency_memberships_one_active_agency_per_host
  on public.agency_memberships(host_id) where status='active';
create index if not exists agency_memberships_agency_status_idx
  on public.agency_memberships(agency_id,status,requested_at desc);
create index if not exists agency_memberships_host_idx on public.agency_memberships(host_id,status);

alter table public.conversations add column if not exists agency_id uuid references public.agencies(id) on delete cascade;
create unique index if not exists conversations_one_agency_chat on public.conversations(agency_id) where agency_id is not null;

alter table public.agency_applications enable row level security;
alter table public.agencies enable row level security;
alter table public.agency_memberships enable row level security;
revoke all on public.agency_applications,public.agencies,public.agency_memberships from anon,authenticated;
grant select on public.agency_applications,public.agencies,public.agency_memberships to authenticated;

drop policy if exists agency_applications_read_own_or_admin on public.agency_applications;
create policy agency_applications_read_own_or_admin on public.agency_applications
for select to authenticated using (
 applicant_id=(select auth.uid()) or private.has_admin_permission('agencies_manage')
);
drop policy if exists agencies_read_active_or_owner_or_admin on public.agencies;
create policy agencies_read_active_or_owner_or_admin on public.agencies
for select to authenticated using (
 status='active' or owner_id=(select auth.uid()) or private.has_admin_permission('agencies_manage')
);
drop policy if exists agency_memberships_read_related on public.agency_memberships;
create policy agency_memberships_read_related on public.agency_memberships
for select to authenticated using (
 host_id=(select auth.uid())
 or exists(select 1 from public.agencies a where a.id=agency_memberships.agency_id and a.owner_id=(select auth.uid()))
 or private.has_admin_permission('agencies_manage')
);

insert into private.admin_permission_catalog(permission_key,label_ar,label_en,description_ar,description_en,sort_order,is_sensitive)
values('agencies_manage','إدارة الوكالات','Agency management','مراجعة طلبات فتح الوكالات وإدارتها.','Review and manage agency applications.',75,true)
on conflict(permission_key) do update set label_ar=excluded.label_ar,label_en=excluded.label_en,description_ar=excluded.description_ar,description_en=excluded.description_en,sort_order=excluded.sort_order,is_sensitive=excluded.is_sensitive;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('agency-verification-docs','agency-verification-docs',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict(id) do update set public=false,file_size_limit=10485760,allowed_mime_types=array['image/jpeg','image/png','image/webp','application/pdf'];

drop policy if exists agency_docs_upload_own_folder on storage.objects;
create policy agency_docs_upload_own_folder on storage.objects
for insert to authenticated with check (
 bucket_id='agency-verification-docs'
 and (storage.foldername(name))[1]=(select auth.uid())::text
);
drop policy if exists agency_docs_read_owner_or_agency_admin on storage.objects;
create policy agency_docs_read_owner_or_agency_admin on storage.objects
for select to authenticated using (
 bucket_id='agency-verification-docs'
 and (
   (storage.foldername(name))[1]=(select auth.uid())::text
   or private.has_admin_permission('agencies_manage')
 )
);

create or replace function private.submit_agency_application(p_agency_name text,p_phone_e164 text,p_id_document_path text)
returns uuid language plpgsql security definer
set search_path='pg_catalog','public','private','storage'
as $$
declare v_user uuid:=auth.uid(); v_id uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if private.is_user_banned(v_user) then raise exception 'Account restricted'; end if;
 if exists(select 1 from public.agencies where owner_id=v_user) then raise exception 'You already own an agency'; end if;
 if char_length(btrim(coalesce(p_agency_name,''))) not between 2 and 80 then raise exception 'Agency name must be 2 to 80 characters'; end if;
 if char_length(coalesce(p_phone_e164,'')) not between 7 and 20 then raise exception 'Enter a valid phone number'; end if;
 if p_id_document_path is null or split_part(p_id_document_path,'/',1)<>v_user::text then raise exception 'Invalid identity document path'; end if;
 if not exists(select 1 from storage.objects where bucket_id='agency-verification-docs' and name=p_id_document_path) then raise exception 'Identity document was not uploaded'; end if;
 insert into public.agency_applications(applicant_id,agency_name,phone_e164,id_document_path)
 values(v_user,btrim(p_agency_name),btrim(p_phone_e164),p_id_document_path) returning id into v_id;
 return v_id;
exception when unique_violation then raise exception 'You already have a pending agency application';
end $$;

create or replace function private.review_agency_application(p_application_id uuid,p_approve boolean,p_review_note text default '')
returns uuid language plpgsql security definer
set search_path='pg_catalog','public','private'
as $$
declare v_actor uuid:=auth.uid(); v_app public.agency_applications%rowtype; v_agency uuid; v_chat uuid;
begin
 if v_actor is null or not private.has_admin_permission('agencies_manage') then raise exception 'Agency management permission required'; end if;
 select * into v_app from public.agency_applications where id=p_application_id for update;
 if not found or v_app.status<>'pending' then raise exception 'Pending application not found'; end if;
 if p_approve then
   if exists(select 1 from public.agencies where owner_id=v_app.applicant_id) then raise exception 'Applicant already owns an agency'; end if;
   insert into public.agencies(owner_id,name,phone_e164,application_id)
   values(v_app.applicant_id,v_app.agency_name,v_app.phone_e164,v_app.id) returning id into v_agency;
   insert into public.conversations(is_group,title,created_by,agency_id)
   values(true,'وكالة '||v_app.agency_name,v_app.applicant_id,v_agency) returning id into v_chat;
   insert into public.conversation_members(conversation_id,user_id) values(v_chat,v_app.applicant_id);
   update public.agency_applications set status='approved',review_note=left(coalesce(p_review_note,''),500),reviewed_by=v_actor,reviewed_at=now() where id=v_app.id;
   perform private.record_admin_audit('agency_application_approved','agency',v_agency::text,coalesce(nullif(btrim(p_review_note),''),'Agency application approved'),jsonb_build_object('application_id',v_app.id,'applicant_id',v_app.applicant_id),jsonb_build_object('agency_name',v_app.agency_name,'owner_id',v_app.applicant_id),jsonb_build_object('source','admin_panel'));
   return v_agency;
 else
   if char_length(btrim(coalesce(p_review_note,'')))<3 then raise exception 'A rejection reason is required'; end if;
   update public.agency_applications set status='rejected',review_note=left(btrim(p_review_note),500),reviewed_by=v_actor,reviewed_at=now() where id=v_app.id;
   perform private.record_admin_audit('agency_application_rejected','agency_application',v_app.id::text,btrim(p_review_note),jsonb_build_object('status','pending'),jsonb_build_object('status','rejected','applicant_id',v_app.applicant_id),jsonb_build_object('source','admin_panel'));
   return null;
 end if;
end $$;

create or replace function private.request_agency_membership(p_agency_id uuid)
returns uuid language plpgsql security definer
set search_path='pg_catalog','public','private'
as $$
declare v_user uuid:=auth.uid(); v_id uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if private.is_user_banned(v_user) then raise exception 'Account restricted'; end if;
 if not exists(select 1 from public.agencies where id=p_agency_id and status='active') then raise exception 'Agency unavailable'; end if;
 if exists(select 1 from public.agency_memberships where host_id=v_user and status='active') then raise exception 'You already belong to an agency'; end if;
 insert into public.agency_memberships(agency_id,host_id,status) values(p_agency_id,v_user,'pending')
 on conflict(agency_id,host_id) do update set status='pending',requested_at=now(),reviewed_at=null
 returning id into v_id;
 return v_id;
end $$;

create or replace function private.decide_agency_membership(p_membership_id uuid,p_approve boolean)
returns void language plpgsql security definer
set search_path='pg_catalog','public','private'
as $$
declare v_user uuid:=auth.uid(); v_member public.agency_memberships%rowtype; v_agency public.agencies%rowtype; v_chat uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select m.* into v_member from public.agency_memberships m join public.agencies a on a.id=m.agency_id
 where m.id=p_membership_id and a.owner_id=v_user and a.status='active' for update of m;
 if not found or v_member.status<>'pending' then raise exception 'Pending membership request not found'; end if;
 if p_approve then
   if exists(select 1 from public.agency_memberships where host_id=v_member.host_id and status='active') then raise exception 'Host already belongs to an agency'; end if;
   select * into v_agency from public.agencies where id=v_member.agency_id;
   select id into v_chat from public.conversations where agency_id=v_agency.id;
   if v_chat is null then raise exception 'Agency chat is unavailable'; end if;
   update public.agency_memberships set status='active',reviewed_at=now() where id=v_member.id;
   insert into public.conversation_members(conversation_id,user_id) values(v_chat,v_member.host_id) on conflict do nothing;
 else
   update public.agency_memberships set status='rejected',reviewed_at=now() where id=v_member.id;
 end if;
end $$;

create or replace function public.submit_agency_application(p_agency_name text,p_phone_e164 text,p_id_document_path text)
returns uuid language sql security definer set search_path='pg_catalog','private'
as $$ select private.submit_agency_application(p_agency_name,p_phone_e164,p_id_document_path); $$;
create or replace function public.review_agency_application(p_application_id uuid,p_approve boolean,p_review_note text default '')
returns uuid language sql security definer set search_path='pg_catalog','private'
as $$ select private.review_agency_application(p_application_id,p_approve,p_review_note); $$;
create or replace function public.request_agency_membership(p_agency_id uuid)
returns uuid language sql security definer set search_path='pg_catalog','private'
as $$ select private.request_agency_membership(p_agency_id); $$;
create or replace function public.decide_agency_membership(p_membership_id uuid,p_approve boolean)
returns void language sql security definer set search_path='pg_catalog','private'
as $$ select private.decide_agency_membership(p_membership_id,p_approve); $$;

revoke all on function private.submit_agency_application(text,text,text) from public,anon,authenticated;
revoke all on function private.review_agency_application(uuid,boolean,text) from public,anon,authenticated;
revoke all on function private.request_agency_membership(uuid) from public,anon,authenticated;
revoke all on function private.decide_agency_membership(uuid,boolean) from public,anon,authenticated;
revoke all on function public.submit_agency_application(text,text,text) from public,anon;
revoke all on function public.review_agency_application(uuid,boolean,text) from public,anon;
revoke all on function public.request_agency_membership(uuid) from public,anon;
revoke all on function public.decide_agency_membership(uuid,boolean) from public,anon;
grant execute on function public.submit_agency_application(text,text,text) to authenticated;
grant execute on function public.review_agency_application(uuid,boolean,text) to authenticated;
grant execute on function public.request_agency_membership(uuid) to authenticated;
grant execute on function public.decide_agency_membership(uuid,boolean) to authenticated;

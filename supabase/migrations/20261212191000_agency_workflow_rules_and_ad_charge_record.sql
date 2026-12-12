
-- Correct and complete additive agency workflow details.
alter table public.agency_ads add column if not exists coins_charged bigint not null default 0;
alter table public.agency_memberships add column if not exists last_exit_approved_at timestamptz;

create or replace function private.request_agency_membership(p_agency_id uuid)
returns uuid language plpgsql security definer
set search_path='pg_catalog','public','private'
as $$
declare v_user uuid:=auth.uid(); v_id uuid; v_owner uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if private.is_user_banned(v_user) then raise exception 'Account restricted'; end if;
 if not exists(select 1 from public.agencies where id=p_agency_id and status='active') then raise exception 'Agency unavailable'; end if;
 if exists(select 1 from public.agency_memberships where host_id=v_user and status='active') then raise exception 'You already belong to an agency'; end if;
 if exists(select 1 from public.agency_exit_requests where host_id=v_user and status='approved' and decided_at>now()-interval '1 hour') then
   raise exception 'You must wait one hour after leaving an agency before joining another';
 end if;
 insert into public.agency_memberships(agency_id,host_id,status) values(p_agency_id,v_user,'pending')
 on conflict(agency_id,host_id) do update set status='pending',requested_at=now(),reviewed_at=null
 returning id into v_id;
 select owner_id into v_owner from public.agencies where id=p_agency_id;
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 values(v_owner,v_user,'agency_membership_request','طلب انضمام جديد','لديك طلب انضمام جديد إلى الوكالة.',v_id);
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select r.user_id,v_user,'agency_membership_request','طلب انضمام جديد','لديك طلب انضمام جديد إلى الوكالة.',v_id
 from public.agency_team_roles r where r.agency_id=p_agency_id and r.role='assistant' and r.is_active;
 return v_id;
end $$;

create or replace function public.request_agency_membership(p_agency_id uuid)
returns uuid language sql security definer set search_path='pg_catalog','private'
as $$ select private.request_agency_membership(p_agency_id); $$;
revoke all on function private.request_agency_membership(uuid) from public,anon,authenticated;
revoke all on function public.request_agency_membership(uuid) from public,anon;
grant execute on function public.request_agency_membership(uuid) to authenticated;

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
   update public.agency_memberships set status='removed',reviewed_at=now(),last_exit_approved_at=now()
   where agency_id=v_req.agency_id and host_id=v_req.host_id and status='active';
   select id into v_chat from public.conversations where agency_id=v_req.agency_id;
   delete from public.conversation_members where conversation_id=v_chat and user_id=v_req.host_id;
   -- Agency team rank is independent from host membership and is intentionally preserved.
 end if;
 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 values(v_req.host_id,auth.uid(),'agency_exit_result',case when p_approve then 'تمت الموافقة' else 'تم الرفض' end,
 case when p_approve then 'تمت الموافقة على طلب خروجك من الوكالة.' else 'تم رفض طلب خروجك من الوكالة.' end,v_req.id);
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
 insert into public.agency_ads(agency_id,advertiser_id,body,coins_charged)
 values(v_agency,auth.uid(),btrim(p_body),v_price) returning id into v_ad;
 return v_ad;
end $$;

create or replace function public.cancel_agency_membership_request(p_membership_id uuid)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v_request public.agency_memberships%rowtype;
begin
 select * into v_request
 from public.agency_memberships
 where id=p_membership_id and host_id=auth.uid() and status='pending'
 for update;
 if not found then raise exception 'Pending request not found'; end if;

 delete from public.agency_memberships where id=v_request.id;

 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select a.owner_id,auth.uid(),'agency_membership_cancelled','إلغاء طلب انضمام','قام أحد المضيفين بإلغاء طلب الانضمام.',v_request.id
 from public.agencies a where a.id=v_request.agency_id;

 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select r.user_id,auth.uid(),'agency_membership_cancelled','إلغاء طلب انضمام','قام أحد المضيفين بإلغاء طلب الانضمام.',v_request.id
 from public.agency_team_roles r
 where r.agency_id=v_request.agency_id and r.role='assistant' and r.is_active;
end $$;

create or replace function public.cancel_agency_exit_request(p_request_id uuid)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v_request public.agency_exit_requests%rowtype;
begin
 select * into v_request
 from public.agency_exit_requests
 where id=p_request_id and host_id=auth.uid() and status='pending'
 for update;
 if not found then raise exception 'Pending exit request not found'; end if;

 update public.agency_exit_requests
 set status='cancelled',decided_at=now()
 where id=v_request.id;

 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select a.owner_id,auth.uid(),'agency_exit_cancelled','إلغاء طلب خروج','قام أحد المضيفين بإلغاء طلب الخروج من الوكالة.',v_request.id
 from public.agencies a where a.id=v_request.agency_id;

 insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
 select r.user_id,auth.uid(),'agency_exit_cancelled','إلغاء طلب خروج','قام أحد المضيفين بإلغاء طلب الخروج من الوكالة.',v_request.id
 from public.agency_team_roles r
 where r.agency_id=v_request.agency_id and r.role='assistant' and r.is_active;
end $$;
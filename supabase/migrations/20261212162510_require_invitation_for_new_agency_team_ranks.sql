create or replace function public.set_agency_team_role(p_agency_id uuid,p_target_user_id uuid,p_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
  if not exists(select 1 from public.agencies where id=p_agency_id and owner_id=auth.uid()) then raise exception 'Only the agent can change ranks'; end if;
  if p_target_user_id=auth.uid() or exists(select 1 from public.agencies where id=p_agency_id and owner_id=p_target_user_id) then
    raise exception 'The agency agent cannot be assigned or changed as team staff';
  end if;
  if p_role not in ('assistant','moderator','member') then raise exception 'Invalid rank'; end if;
  if not exists(select 1 from public.agency_team_roles where agency_id=p_agency_id and user_id=p_target_user_id and is_active) then
    raise exception 'New team ranks must be assigned through an invitation';
  end if;
  update public.agency_team_invitations set status='cancelled',responded_at=now()
    where agency_id=p_agency_id and target_user_id=p_target_user_id and status='pending';
  update public.messages set metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('status','cancelled')
    where message_type='agency_team_invitation'
      and metadata->>'agency_invitation_id' in (
        select id::text from public.agency_team_invitations
        where agency_id=p_agency_id and target_user_id=p_target_user_id and status='cancelled'
      );
  if p_role='member' then
    update public.agency_team_roles set is_active=false,updated_at=now() where agency_id=p_agency_id and user_id=p_target_user_id;
  else
    update public.agency_team_roles set role=p_role,appointed_by=auth.uid(),updated_at=now()
      where agency_id=p_agency_id and user_id=p_target_user_id and is_active;
  end if;
  insert into public.notifications(user_id,actor_id,notification_type,title,body)
    values(p_target_user_id,auth.uid(),'agency_team_rank_changed','تغيير رتبة الوكالة','تم تحديث رتبتك داخل الوكالة.');
end $$;
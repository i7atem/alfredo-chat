create or replace function public.set_agency_team_role(p_agency_id uuid,p_target_user_id uuid,p_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
  if not exists(select 1 from public.agencies where id=p_agency_id and owner_id=auth.uid()) then raise exception 'Only the agent can change ranks'; end if;
  if p_target_user_id=auth.uid() or exists(select 1 from public.agencies where id=p_agency_id and owner_id=p_target_user_id) then
    raise exception 'The agency agent cannot be assigned or changed as team staff';
  end if;
  if p_role not in ('assistant','moderator','member') then raise exception 'Invalid rank'; end if;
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
    insert into public.agency_team_roles(agency_id,user_id,role,appointed_by)
      values(p_agency_id,p_target_user_id,p_role,auth.uid())
      on conflict(agency_id,user_id) do update set role=excluded.role,is_active=true,appointed_by=excluded.appointed_by,updated_at=now();
  end if;
  insert into public.notifications(user_id,actor_id,notification_type,title,body)
    values(p_target_user_id,auth.uid(),'agency_team_rank_changed','تغيير رتبة الوكالة','تم تحديث رتبتك داخل الوكالة.');
end $$;
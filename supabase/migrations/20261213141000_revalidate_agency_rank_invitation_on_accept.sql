create or replace function public.respond_agency_team_invitation(p_invitation_id uuid, p_accept boolean)
returns void
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'private'
as $function$
declare
  v public.agency_team_invitations%rowtype;
  v_status text;
  v_agency_owner uuid;
  v_agency_active boolean;
  v_inviter_still_authorized boolean;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select * into v
  from public.agency_team_invitations
  where id=p_invitation_id and target_user_id=auth.uid()
  for update;

  if not found or v.status<>'pending' then
    raise exception 'Pending invitation not found';
  end if;

  select owner_id, status='active'
    into v_agency_owner, v_agency_active
  from public.agencies
  where id=v.agency_id
  for share;

  select (
    v.invited_by=v_agency_owner
    or (
      v.role='moderator'
      and exists(
        select 1 from public.agency_team_roles
        where agency_id=v.agency_id
          and user_id=v.invited_by
          and role='assistant'
          and is_active
      )
    )
  ) into v_inviter_still_authorized;

  if coalesce(v_agency_active,false)=false
     or coalesce(v_inviter_still_authorized,false)=false then
    update public.agency_team_invitations
      set status='cancelled', responded_at=now()
      where id=v.id;

    update public.messages
      set metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('status','cancelled')
      where message_type='agency_team_invitation'
        and metadata->>'agency_invitation_id'=v.id::text;

    insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
      values(v.target_user_id,v.invited_by,'agency_team_invitation_cancelled',
        'تم إلغاء دعوة الفريق',
        'لم تعد الدعوة صالحة بسبب تغير صلاحيات الوكالة.',
        v.id);
    return;
  end if;

  if exists(
    select 1 from public.agencies
    where id=v.agency_id and owner_id=v.target_user_id
  ) then
    raise exception 'The agency agent cannot accept a team rank';
  end if;

  v_status:=case when p_accept then 'accepted' else 'rejected' end;

  update public.agency_team_invitations
    set status=v_status, responded_at=now()
    where id=v.id;

  if p_accept then
    insert into public.agency_team_roles(agency_id,user_id,role,appointed_by)
      values(v.agency_id,v.target_user_id,v.role,v.invited_by)
      on conflict(agency_id,user_id) do update
        set role=excluded.role,is_active=true,
            appointed_by=excluded.appointed_by,updated_at=now();
  end if;

  update public.messages
    set metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('status',v_status)
    where message_type='agency_team_invitation'
      and metadata->>'agency_invitation_id'=v.id::text;

  insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
    values(v.invited_by,auth.uid(),'agency_team_invitation_result',
      case when p_accept then 'تم قبول دعوة الفريق' else 'تم رفض دعوة الفريق' end,
      case when p_accept then 'تم قبول دعوة رتبة الوكالة.' else 'تم رفض دعوة رتبة الوكالة.' end,
      v.id);
end
$function$;
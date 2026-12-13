create or replace function public.invite_agency_team_role(p_agency_id uuid,p_target_user_id uuid,p_role text,p_room_id uuid)
returns uuid language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare
  v_actor uuid:=auth.uid(); v_owner boolean; v_actor_role text; v_id uuid; v_conv uuid; v_room_owner uuid; v_agency_name text;
begin
  if v_actor is null then raise exception 'Authentication required'; end if;
  select exists(select 1 from public.agencies where id=p_agency_id and owner_id=v_actor and status='active') into v_owner;
  select role into v_actor_role from public.agency_team_roles where agency_id=p_agency_id and user_id=v_actor and is_active;
  if not v_owner and v_actor_role is null then raise exception 'Agency team permission required'; end if;
  if exists(select 1 from public.agencies where id=p_agency_id and owner_id=p_target_user_id) then raise exception 'Cannot assign a rank to the agency agent'; end if;
  if p_role not in ('assistant','moderator') then raise exception 'Invalid team role'; end if;
  if not v_owner and (v_actor_role<>'assistant' or p_role<>'moderator') then raise exception 'Assistants can appoint moderators only'; end if;
  select owner_id into v_room_owner from public.rooms where id=p_room_id;
  if v_room_owner is null then raise exception 'Room not found'; end if;
  if not exists(select 1 from public.agencies a where a.id=p_agency_id and
    (a.owner_id=v_room_owner or exists(select 1 from public.agency_memberships m where m.agency_id=a.id and m.host_id=v_room_owner and m.status='active'))) then
    raise exception 'Room does not belong to this agency';
  end if;
  if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=p_target_user_id) then raise exception 'Target member must be present in the room'; end if;
  if exists(select 1 from public.agency_team_roles where agency_id=p_agency_id and user_id=p_target_user_id and is_active) then raise exception 'Member already has an agency rank'; end if;
  insert into public.agency_team_invitations(agency_id,target_user_id,invited_by,role,room_id)
    values(p_agency_id,p_target_user_id,v_actor,p_role,p_room_id) returning id into v_id;
  select a.name into v_agency_name from public.agencies a where a.id=p_agency_id;
  select c.id into v_conv from public.conversations c
    join public.conversation_members cm on cm.conversation_id=c.id
    where c.is_group=false and cm.user_id=v_actor
      and exists(select 1 from public.conversation_members cm2 where cm2.conversation_id=c.id and cm2.user_id=p_target_user_id)
    limit 1;
  if v_conv is null then
    insert into public.conversations(is_group,title,created_by) values(false,'دعوة رتبة وكالة',v_actor) returning id into v_conv;
    insert into public.conversation_members(conversation_id,user_id) values(v_conv,v_actor),(v_conv,p_target_user_id);
  end if;
  insert into public.messages(conversation_id,sender_id,body,message_type,metadata)
  values(v_conv,v_actor,'دعوة للانضمام إلى فريق وكالة '||coalesce(v_agency_name,'')||' كـ '||
    case when p_role='assistant' then 'مساعد' else 'مشرف' end||'.','agency_team_invitation',
    jsonb_build_object('agency_invitation_id',v_id,'agency_id',p_agency_id,'room_id',p_room_id,'role',p_role,'status','pending'));
  insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
    values(p_target_user_id,v_actor,'agency_team_invitation','دعوة رتبة وكالة','لديك دعوة جديدة للانضمام إلى فريق وكالة.',v_id);
  return v_id;
end $$;

create or replace function public.set_agency_team_role(p_agency_id uuid,p_target_user_id uuid,p_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
  if not exists(select 1 from public.agencies where id=p_agency_id and owner_id=auth.uid()) then raise exception 'Only the agent can change ranks'; end if;
  if p_target_user_id=auth.uid() or exists(select 1 from public.agencies where id=p_agency_id and owner_id=p_target_user_id) then
    raise exception 'The agency agent cannot be assigned or changed as team staff';
  end if;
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

create or replace function public.respond_agency_team_invitation(p_invitation_id uuid,p_accept boolean)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
declare v public.agency_team_invitations%rowtype; v_status text;
begin
  select * into v from public.agency_team_invitations where id=p_invitation_id and target_user_id=auth.uid() for update;
  if not found or v.status<>'pending' then raise exception 'Pending invitation not found'; end if;
  if exists(select 1 from public.agencies where id=v.agency_id and owner_id=v.target_user_id) then raise exception 'The agency agent cannot accept a team rank'; end if;
  v_status:=case when p_accept then 'accepted' else 'rejected' end;
  update public.agency_team_invitations set status=v_status,responded_at=now() where id=v.id;
  if p_accept then
    insert into public.agency_team_roles(agency_id,user_id,role,appointed_by)
      values(v.agency_id,v.target_user_id,v.role,v.invited_by)
      on conflict(agency_id,user_id) do update
        set role=excluded.role,is_active=true,appointed_by=excluded.appointed_by,updated_at=now();
  end if;
  update public.messages set metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('status',v_status)
    where message_type='agency_team_invitation' and metadata->>'agency_invitation_id'=v.id::text;
  insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
    values(v.invited_by,auth.uid(),'agency_team_invitation_result',
      case when p_accept then 'تم قبول دعوة الفريق' else 'تم رفض دعوة الفريق' end,
      case when p_accept then 'تم قبول دعوة رتبة الوكالة.' else 'تم رفض دعوة رتبة الوكالة.' end,v.id);
end $$;
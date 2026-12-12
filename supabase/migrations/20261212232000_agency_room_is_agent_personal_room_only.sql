-- The agency's voice room is the room owned by the agent only.
-- A host who joins an agency keeps their own personal room independent.

create or replace function private.agency_for_room(p_room_id uuid)
returns uuid
language sql
stable
security definer
set search_path to 'pg_catalog','public'
as $function$
  select a.id
  from public.rooms rm
  join public.agencies a on a.owner_id=rm.owner_id and a.status='active'
  where rm.id=p_room_id
  limit 1;
$function$;

-- Membership must never turn a host's personal room into an agency room.
drop trigger if exists agency_memberships_sync_room_members on public.agency_memberships;

-- A team invitation can only be issued while the target is present in the
-- actual agency room, which is the agent owner's existing room.
create or replace function public.invite_agency_team_role(
  p_agency_id uuid,
  p_target_user_id uuid,
  p_role text,
  p_room_id uuid
)
returns uuid
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare
  v_actor uuid:=auth.uid();
  v_owner boolean;
  v_actor_role text;
  v_id uuid;
  v_conv uuid;
  v_room_owner uuid;
  v_agency_name text;
begin
  if v_actor is null then raise exception 'Authentication required'; end if;
  if p_target_user_id is null or p_target_user_id=v_actor then raise exception 'Invalid invitation target'; end if;
  if private.is_user_banned(v_actor) or private.is_user_banned(p_target_user_id) then raise exception 'Account restricted'; end if;
  if exists(select 1 from public.user_blocks b where (b.blocker_id=v_actor and b.blocked_id=p_target_user_id) or (b.blocker_id=p_target_user_id and b.blocked_id=v_actor)) then raise exception 'Messaging unavailable'; end if;

  select exists(select 1 from public.agencies where id=p_agency_id and owner_id=v_actor and status='active') into v_owner;
  select role into v_actor_role from public.agency_team_roles where agency_id=p_agency_id and user_id=v_actor and is_active;
  if not v_owner and v_actor_role is null then raise exception 'Agency team permission required'; end if;

  if exists(select 1 from public.agencies where id=p_agency_id and owner_id=p_target_user_id) then
    raise exception 'Cannot assign a rank to the agency agent';
  end if;
  if p_role not in ('assistant','moderator') then raise exception 'Invalid team role'; end if;
  if not v_owner and (v_actor_role<>'assistant' or p_role<>'moderator') then
    raise exception 'Assistants can appoint moderators only';
  end if;
  if exists(select 1 from public.agency_team_invitations where agency_id=p_agency_id and target_user_id=p_target_user_id and status='pending') then
    raise exception 'A pending agency rank invitation already exists';
  end if;

  select owner_id into v_room_owner from public.rooms where id=p_room_id;
  if v_room_owner is null then raise exception 'Room not found'; end if;
  if not exists(
    select 1 from public.agencies a
    where a.id=p_agency_id and a.status='active' and a.owner_id=v_room_owner
  ) then
    raise exception 'Invitations must be sent from the agency owner room';
  end if;
  if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=p_target_user_id) then
    raise exception 'Target member must be present in the agency room';
  end if;
  if exists(select 1 from public.agency_team_roles where agency_id=p_agency_id and user_id=p_target_user_id and is_active) then
    raise exception 'Member already has an agency rank';
  end if;

  insert into public.agency_team_invitations(agency_id,target_user_id,invited_by,role,room_id)
    values(p_agency_id,p_target_user_id,v_actor,p_role,p_room_id) returning id into v_id;
  select a.name into v_agency_name from public.agencies a where a.id=p_agency_id;

  select c.id into v_conv
  from public.conversations c
  join public.conversation_members cm on cm.conversation_id=c.id
  where c.is_group=false and cm.user_id=v_actor
    and exists(select 1 from public.conversation_members cm2 where cm2.conversation_id=c.id and cm2.user_id=p_target_user_id)
    and (select count(*) from public.conversation_members cm3 where cm3.conversation_id=c.id)=2
  limit 1;

  if v_conv is null then
    insert into public.conversations(is_group,title,created_by)
    values(false,'دعوة رتبة وكالة',v_actor) returning id into v_conv;
    insert into public.conversation_members(conversation_id,user_id)
    values(v_conv,v_actor),(v_conv,p_target_user_id);
  end if;

  insert into public.messages(conversation_id,sender_id,body,message_type,metadata)
  values(
    v_conv,
    v_actor,
    'دعوة للانضمام إلى فريق وكالة '||coalesce(v_agency_name,'')||' كـ '||
      case when p_role='assistant' then 'مساعد' else 'مشرف' end||'.',
    'agency_team_invitation',
    jsonb_build_object('agency_invitation_id',v_id,'agency_id',p_agency_id,'room_id',p_room_id,'role',p_role,'status','pending')
  );
  insert into public.notifications(user_id,actor_id,notification_type,title,body,reference_id)
  values(p_target_user_id,v_actor,'agency_team_invitation','دعوة رتبة وكالة','لديك دعوة جديدة للانضمام إلى فريق وكالة.',v_id);
  return v_id;
end
$function$;

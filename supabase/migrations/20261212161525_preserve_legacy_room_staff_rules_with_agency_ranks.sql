create or replace function public.moderate_room_member(p_room_id uuid,p_user_id uuid,p_action text,p_duration_minutes integer default null,p_reason text default '')
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_owner uuid; v_actor text; v_target text; v_expiry timestamptz; v_agency uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_action not in ('mute','unmute','remove_mic','kick') then raise exception 'Invalid moderation action'; end if;
 select owner_id into v_owner from public.rooms where id=p_room_id;
 if v_owner is null then raise exception 'Room not found'; end if;
 v_agency:=private.agency_for_room(p_room_id);
 v_actor:=coalesce(private.agency_role_for_room(p_room_id,auth.uid()),(select staff_role from public.room_members where room_id=p_room_id and user_id=auth.uid()),'member');
 v_target:=coalesce(private.agency_role_for_room(p_room_id,p_user_id),(select staff_role from public.room_members where room_id=p_room_id and user_id=p_user_id),'member');
 if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=p_user_id) then raise exception 'Target member is not in this room'; end if;
 if p_user_id=auth.uid() or p_user_id=v_owner then raise exception 'Cannot moderate this member'; end if;
 if v_agency is not null and exists(select 1 from public.agencies where id=v_agency and owner_id=p_user_id) then raise exception 'Cannot moderate the agency agent'; end if;
 if auth.uid()<>v_owner then
   if v_agency is null then
     if v_actor not in ('assistant','moderator') then raise exception 'Room moderation permission required'; end if;
     if v_target<>'member' then raise exception 'Helpers cannot moderate other room staff'; end if;
   else
     if v_actor not in ('assistant','moderator','agent') then raise exception 'Room moderation permission required'; end if;
     if v_actor='moderator' and v_target<>'member' then raise exception 'Moderators can only moderate regular members'; end if;
     if v_actor='assistant' and v_target not in ('member','moderator') then raise exception 'Assistants cannot moderate assistants or agents'; end if;
     if p_action in ('mute','unmute') and v_actor='moderator' then raise exception 'Moderators cannot mute members'; end if;
   end if;
 end if;
 if p_action='mute' then update public.room_members set admin_muted=true,is_muted=true where room_id=p_room_id and user_id=p_user_id;
 elsif p_action='unmute' then update public.room_members set admin_muted=false,is_muted=true where room_id=p_room_id and user_id=p_user_id;
 elsif p_action='remove_mic' then update public.room_members set seat_number=null,member_role='listener',is_muted=true where room_id=p_room_id and user_id=p_user_id;
 elsif p_action='kick' then
   if p_duration_minutes is not null and p_duration_minutes not in (5,10,60,1440) then raise exception 'Invalid kick duration'; end if;
   v_expiry:=case when p_duration_minutes is null then null else now()+make_interval(mins=>p_duration_minutes) end;
   insert into public.room_bans(room_id,user_id,created_by,reason,expires_at) values(p_room_id,p_user_id,auth.uid(),coalesce(p_reason,''),v_expiry)
     on conflict(room_id,user_id) do update set created_by=excluded.created_by,reason=excluded.reason,expires_at=excluded.expires_at,created_at=now();
   delete from public.room_members where room_id=p_room_id and user_id=p_user_id;
 end if;
end $$;

create or replace function public.set_room_mic_lock_moderator_only(p_room_id uuid,p_locked boolean)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_owner uuid; v_actor text; v_agency uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select owner_id into v_owner from public.rooms where id=p_room_id;
 if v_owner is null then raise exception 'Room not found'; end if;
 v_agency:=private.agency_for_room(p_room_id);
 v_actor:=coalesce(private.agency_role_for_room(p_room_id,auth.uid()),(select staff_role from public.room_members where room_id=p_room_id and user_id=auth.uid()),'member');
 if auth.uid()<>v_owner then
   if v_agency is null and v_actor<>'moderator' then raise exception 'Only the room owner or moderator can lock microphones'; end if;
   if v_agency is not null and v_actor not in ('agent','assistant','moderator') then raise exception 'Only agency staff can lock microphones'; end if;
 end if;
 update public.rooms set mic_locked=p_locked,updated_at=now() where id=p_room_id;
end $$;

create or replace function public.assign_room_seat(p_room_id uuid,p_user_id uuid,p_seat_number smallint)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_owner uuid; v_actor text; v_target text; v_muted boolean; v_locked boolean; v_mic_count smallint; v_agency uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select owner_id,mic_locked,mic_count into v_owner,v_locked,v_mic_count from public.rooms where id=p_room_id;
 if v_owner is null then raise exception 'Room not found'; end if;
 v_agency:=private.agency_for_room(p_room_id);
 v_actor:=coalesce(private.agency_role_for_room(p_room_id,auth.uid()),(select staff_role from public.room_members where room_id=p_room_id and user_id=auth.uid()),'member');
 if auth.uid()<>v_owner then
   if v_agency is null and v_actor not in ('assistant','moderator') then raise exception 'Room microphone management permission required'; end if;
   if v_agency is not null and v_actor not in ('assistant','moderator','agent') then raise exception 'Room microphone management permission required'; end if;
 end if;
 select coalesce(private.agency_role_for_room(p_room_id,p_user_id),staff_role),admin_muted into v_target,v_muted from public.room_members where room_id=p_room_id and user_id=p_user_id;
 if not found then raise exception 'Target member is not in this room'; end if;
 if p_user_id=auth.uid() or p_user_id=v_owner then raise exception 'Cannot assign this microphone seat'; end if;
 if v_target='agent' then raise exception 'Cannot assign microphone seat to the agency agent'; end if;
 if (v_agency is null or v_actor<>'agent') and v_target<>'member' then raise exception 'Only the agent can assign microphone seats to staff'; end if;
 if v_muted then raise exception 'Member is muted by room staff'; end if;
 if v_locked and v_target='member' then raise exception 'Room microphones are locked'; end if;
 if p_seat_number<1 or p_seat_number>v_mic_count then raise exception 'Invalid microphone seat'; end if;
 if exists(select 1 from public.room_members where room_id=p_room_id and seat_number=p_seat_number and user_id<>p_user_id) then raise exception 'Microphone seat is occupied'; end if;
 update public.room_members set member_role='speaker',seat_number=p_seat_number,is_muted=true where room_id=p_room_id and user_id=p_user_id;
end $$;

create or replace function public.set_room_staff_role(p_room_id uuid,p_user_id uuid,p_staff_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_owner uuid; v_actor text; v_target text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_staff_role not in ('member','moderator','assistant') then raise exception 'Invalid room role'; end if;
 if private.agency_for_room(p_room_id) is not null then raise exception 'Agency room ranks must be managed through agency invitations'; end if;
 select owner_id into v_owner from public.rooms where id=p_room_id;
 if v_owner is null then raise exception 'Room not found'; end if;
 select staff_role into v_actor from public.room_members where room_id=p_room_id and user_id=auth.uid();
 select staff_role into v_target from public.room_members where room_id=p_room_id and user_id=p_user_id;
 if v_target is null then raise exception 'Target member is not in this room'; end if;
 if p_user_id=v_owner or p_user_id=auth.uid() then raise exception 'Cannot change this room role'; end if;
 if auth.uid()=v_owner then null;
 elsif coalesce(v_actor,'member')='assistant' and p_staff_role='moderator' and coalesce(v_target,'member')='member' then null;
 else raise exception 'Room role assignment permission required'; end if;
 if auth.uid()<>v_owner and (p_staff_role='assistant' or coalesce(v_target,'member')<>'member') then raise exception 'Assistant cannot assign or change assistant roles'; end if;
 update public.room_members set staff_role=p_staff_role where room_id=p_room_id and user_id=p_user_id;
end $$;

revoke all on function public.moderate_room_member(uuid,uuid,text,integer,text),public.set_room_mic_lock_moderator_only(uuid,boolean),public.assign_room_seat(uuid,uuid,smallint),public.set_room_staff_role(uuid,uuid,text) from public,anon;
grant execute on function public.moderate_room_member(uuid,uuid,text,integer,text),public.set_room_mic_lock_moderator_only(uuid,boolean),public.assign_room_seat(uuid,uuid,smallint),public.set_room_staff_role(uuid,uuid,text) to authenticated;
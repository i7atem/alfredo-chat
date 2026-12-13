create or replace function private.admin_change_member_code(target_user uuid,new_code text,change_reason text) returns void language plpgsql security definer set search_path='' as $$
declare old_code text;
begin
 if auth.uid() is null or not private.has_admin_permission('members_manage') then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if target_user is null or new_code is null or new_code !~ '^[0-9]{8}$' then raise exception 'INVALID_MEMBER_CODE' using errcode='22023'; end if;
 if change_reason is null or char_length(trim(change_reason))<3 or char_length(change_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 select user_code into old_code from public.profiles where id=target_user for update;
 if not found then raise exception 'MEMBER_NOT_FOUND' using errcode='P0002'; end if;
 if exists(select 1 from public.profiles where user_code=new_code and id<>target_user) then raise exception 'MEMBER_CODE_ALREADY_USED' using errcode='23505'; end if;
 update public.profiles set user_code=new_code where id=target_user;
 perform private.record_admin_audit('member_code_changed','member',target_user::text,trim(change_reason),jsonb_build_object('user_code',old_code),jsonb_build_object('user_code',new_code),jsonb_build_object('source','admin_panel'));
end; $$;
create or replace function private.admin_update_room(p_room_id uuid,p_room_code text,p_name text,p_description text,p_status text,p_mic_count integer,p_is_public boolean,p_reason text) returns void language plpgsql security definer set search_path='' as $$
declare old_row jsonb; new_row jsonb;
begin
 if auth.uid() is null or not private.has_admin_permission('rooms_manage') then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if p_reason is null or char_length(trim(p_reason))<3 or char_length(p_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 if p_room_code is null or p_room_code !~ '^R-[A-Z0-9]{6,12}$' then raise exception 'INVALID_ROOM_CODE' using errcode='22023'; end if;
 if p_name is null or char_length(trim(p_name)) not between 2 and 50 then raise exception 'INVALID_ROOM_NAME' using errcode='22023'; end if;
 if p_description is null or char_length(p_description)>300 then raise exception 'INVALID_ROOM_DESCRIPTION' using errcode='22023'; end if;
 if p_status not in ('open','closed','suspended') then raise exception 'INVALID_ROOM_STATUS' using errcode='22023'; end if;
 if p_mic_count not between 1 and 30 then raise exception 'INVALID_MIC_COUNT' using errcode='22023'; end if;
 select jsonb_build_object('room_code',room_code,'name',name,'description',description,'status',status,'mic_count',mic_count,'is_public',is_public) into old_row from public.rooms where id=p_room_id for update;
 if not found then raise exception 'ROOM_NOT_FOUND' using errcode='P0002'; end if;
 update public.rooms set room_code=upper(trim(p_room_code)),name=trim(p_name),description=p_description,status=p_status,mic_count=p_mic_count,is_public=p_is_public,updated_at=now() where id=p_room_id;
 select jsonb_build_object('room_code',room_code,'name',name,'description',description,'status',status,'mic_count',mic_count,'is_public',is_public) into new_row from public.rooms where id=p_room_id;
 perform private.record_admin_audit('room_updated','room',p_room_id::text,trim(p_reason),old_row,new_row,jsonb_build_object('source','admin_panel'));
end; $$;
create or replace function private.admin_delete_room(target_room uuid,delete_reason text) returns void language plpgsql security definer set search_path='' as $$
declare snapshot jsonb;
begin
 if auth.uid() is null or not private.has_admin_permission('rooms_manage') then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if delete_reason is null or char_length(trim(delete_reason))<3 or char_length(delete_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 select jsonb_build_object('room_code',room_code,'name',name,'owner_id',owner_id,'status',status,'mic_count',mic_count) into snapshot from public.rooms where id=target_room for update;
 if not found then raise exception 'ROOM_NOT_FOUND' using errcode='P0002'; end if;
 perform private.record_admin_audit('room_deleted','room',target_room::text,trim(delete_reason),snapshot,null,jsonb_build_object('source','admin_panel','cascade','room-related rows follow existing foreign-key rules'));
 delete from public.room_members where room_id=target_room; delete from public.rooms where id=target_room;
end; $$;
create or replace function private.admin_set_app_setting(p_key text,p_value jsonb,p_reason text) returns void language plpgsql security definer set search_path='' as $$
declare old_value jsonb;
begin
 if auth.uid() is null or not private.has_admin_permission('app_settings_manage') then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if p_key is null or p_key !~ '^[a-z][a-z0-9_]{2,79}$' then raise exception 'INVALID_SETTING_KEY' using errcode='22023'; end if;
 if p_value is null or pg_column_size(p_value)>16384 then raise exception 'INVALID_SETTING_VALUE' using errcode='22023'; end if;
 if p_reason is null or char_length(trim(p_reason))<3 or char_length(p_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 select value into old_value from public.app_settings where key=p_key for update;
 insert into public.app_settings(key,value,updated_by,updated_at) values(p_key,p_value,auth.uid(),now()) on conflict(key) do update set value=excluded.value,updated_by=excluded.updated_by,updated_at=now();
 perform private.record_admin_audit('app_setting_updated','app_setting',p_key,trim(p_reason),old_value,p_value,jsonb_build_object('source','admin_panel'));
end; $$;
create or replace function private.set_member_role(target_user uuid,new_role text) returns void language plpgsql security definer set search_path='pg_catalog','public','private' as $$
declare actor_role text; old_role text;
begin
 actor_role:=private.get_current_role();
 if actor_role<>'super_admin' and not private.has_admin_permission('role_management') then raise exception 'Not authorized'; end if;
 if target_user is null or target_user=auth.uid() then raise exception 'Cannot change your own role'; end if;
 if new_role not in ('member','support','admin') then raise exception 'Invalid role'; end if;
 if actor_role='admin' and new_role='admin' then raise exception 'Only the system owner can appoint admins'; end if;
 if exists(select 1 from private.user_roles where user_id=target_user and role='super_admin') then raise exception 'System owner role is protected'; end if;
 select role into old_role from private.user_roles where user_id=target_user for update;
 if not found then raise exception 'User not found'; end if;
 update private.user_roles set role=new_role where user_id=target_user;
 if new_role<>'admin' then delete from private.user_admin_permissions where user_id=target_user; end if;
 perform private.record_admin_audit('member_role_changed','member',target_user::text,'Role updated from admin panel',jsonb_build_object('role',old_role),jsonb_build_object('role',new_role),jsonb_build_object('source','admin_panel'));
end; $$;
create or replace function private.admin_list_members() returns table(user_id uuid,user_code character varying,display_name text,country_iso character,role text,created_at timestamptz)
language plpgsql stable security definer set search_path='pg_catalog','public','private' as $$
begin
 if not (private.get_current_role()='support' or private.has_admin_permission('members_manage')) then raise exception 'Not authorized'; end if;
 return query select p.id,p.user_code,coalesce(p.display_name,'Member'),p.country_iso,r.role,p.created_at from public.profiles p join private.user_roles r on r.user_id=p.id order by p.created_at desc limit 500;
end; $$;

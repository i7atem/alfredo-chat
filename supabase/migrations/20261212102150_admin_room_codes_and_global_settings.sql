alter table public.rooms add column if not exists room_code text;
update public.rooms set room_code='R-'||upper(substr(replace(id::text,'-',''),1,8)) where room_code is null;
alter table public.rooms alter column room_code set not null;
create unique index if not exists rooms_room_code_uidx on public.rooms(room_code);
create index if not exists rooms_status_created_at_idx on public.rooms(status,created_at desc);

create or replace function private.admin_update_room(
 p_room_id uuid,p_room_code text,p_name text,p_description text,p_status text,
 p_mic_count integer,p_is_public boolean,p_reason text
) returns void language plpgsql security definer set search_path=''
as $$
declare old_row jsonb; new_row jsonb;
begin
 if auth.uid() is null or not private.has_any_role(array['admin','super_admin']) then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if p_reason is null or char_length(trim(p_reason))<3 or char_length(p_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 if p_room_code is null or p_room_code !~ '^R-[A-Z0-9]{6,12}$' then raise exception 'INVALID_ROOM_CODE' using errcode='22023'; end if;
 if p_name is null or char_length(trim(p_name)) not between 2 and 50 then raise exception 'INVALID_ROOM_NAME' using errcode='22023'; end if;
 if p_description is null or char_length(p_description)>300 then raise exception 'INVALID_ROOM_DESCRIPTION' using errcode='22023'; end if;
 if p_status not in ('open','closed','suspended') then raise exception 'INVALID_ROOM_STATUS' using errcode='22023'; end if;
 if p_mic_count not between 1 and 30 then raise exception 'INVALID_MIC_COUNT' using errcode='22023'; end if;
 select jsonb_build_object('room_code',room_code,'name',name,'description',description,'status',status,'mic_count',mic_count,'is_public',is_public)
 into old_row from public.rooms where id=p_room_id for update;
 if not found then raise exception 'ROOM_NOT_FOUND' using errcode='P0002'; end if;
 update public.rooms set room_code=upper(trim(p_room_code)),name=trim(p_name),description=p_description,status=p_status,mic_count=p_mic_count,is_public=p_is_public,updated_at=now() where id=p_room_id;
 select jsonb_build_object('room_code',room_code,'name',name,'description',description,'status',status,'mic_count',mic_count,'is_public',is_public)
 into new_row from public.rooms where id=p_room_id;
 perform private.record_admin_audit('room_updated','room',p_room_id::text,trim(p_reason),old_row,new_row,'{"source":"admin_panel"}'::jsonb);
end $$;
revoke all on function private.admin_update_room(uuid,text,text,text,text,integer,boolean,text) from public,anon,authenticated;
create or replace function public.admin_update_room(p_room_id uuid,p_room_code text,p_name text,p_description text,p_status text,p_mic_count integer,p_is_public boolean,p_reason text)
returns void language sql security invoker set search_path=''
as $$ select private.admin_update_room(p_room_id,p_room_code,p_name,p_description,p_status,p_mic_count,p_is_public,p_reason); $$;
revoke all on function public.admin_update_room(uuid,text,text,text,text,integer,boolean,text) from public,anon;
grant execute on function public.admin_update_room(uuid,text,text,text,text,integer,boolean,text) to authenticated;

create or replace function private.admin_set_app_setting(p_key text,p_value jsonb,p_reason text)
returns void language plpgsql security definer set search_path=''
as $$
declare old_value jsonb;
begin
 if auth.uid() is null or not private.has_any_role(array['admin','super_admin']) then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if p_key is null or p_key !~ '^[a-z][a-z0-9_]{2,79}$' then raise exception 'INVALID_SETTING_KEY' using errcode='22023'; end if;
 if p_value is null or pg_column_size(p_value)>16384 then raise exception 'INVALID_SETTING_VALUE' using errcode='22023'; end if;
 if p_reason is null or char_length(trim(p_reason))<3 or char_length(p_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 select value into old_value from public.app_settings where key=p_key for update;
 insert into public.app_settings(key,value,updated_by,updated_at) values(p_key,p_value,auth.uid(),now())
 on conflict(key) do update set value=excluded.value,updated_by=excluded.updated_by,updated_at=now();
 perform private.record_admin_audit('app_setting_updated','app_setting',p_key,trim(p_reason),old_value,p_value,'{"source":"admin_panel"}'::jsonb);
end $$;
revoke all on function private.admin_set_app_setting(text,jsonb,text) from public,anon,authenticated;
create or replace function public.admin_set_app_setting(p_key text,p_value jsonb,p_reason text)
returns void language sql security invoker set search_path=''
as $$ select private.admin_set_app_setting(p_key,p_value,p_reason); $$;
revoke all on function public.admin_set_app_setting(text,jsonb,text) from public,anon;
grant execute on function public.admin_set_app_setting(text,jsonb,text) to authenticated;

-- Extend audit coverage to role, restriction, and wallet operations.
create or replace function private.set_member_role(target_user uuid,new_role text)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare actor_role text; old_role text;
begin
 actor_role:=private.get_current_role();
 if actor_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 if target_user is null or target_user=auth.uid() then raise exception 'Cannot change your own role'; end if;
 if new_role not in ('member','support','admin') then raise exception 'Invalid role'; end if;
 if actor_role='admin' and new_role='admin' then raise exception 'Only the system owner can appoint admins'; end if;
 if exists(select 1 from private.user_roles where user_id=target_user and role='super_admin') then raise exception 'System owner role is protected'; end if;
 select role into old_role from private.user_roles where user_id=target_user for update;
 if not found then raise exception 'User not found'; end if;
 update private.user_roles set role=new_role where user_id=target_user;
 perform private.record_admin_audit('member_role_changed','member',target_user::text,'Role updated from admin panel',jsonb_build_object('role',old_role),jsonb_build_object('role',new_role),'{"source":"admin_panel"}'::jsonb);
end $$;

create or replace function private.set_user_ban(target_user uuid,should_ban boolean,ban_reason text,ban_expires_at timestamptz default null)
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare actor_role text; old_state jsonb; new_state jsonb;
begin
 actor_role:=private.get_current_role();
 if actor_role not in ('admin','super_admin') then raise exception 'Not authorized'; end if;
 if target_user is null or target_user=auth.uid() then raise exception 'Invalid target user'; end if;
 if exists(select 1 from private.user_roles where user_id=target_user and role='super_admin') then raise exception 'System owner cannot be restricted'; end if;
 if should_ban and char_length(coalesce(ban_reason,''))<3 then raise exception 'A reason is required'; end if;
 select jsonb_build_object('status',status,'reason',reason,'expires_at',expires_at) into old_state from public.user_restrictions where user_id=target_user for update;
 insert into public.user_restrictions(user_id,status,reason,expires_at,updated_by)
 values(target_user,case when should_ban then 'banned' else 'active' end,coalesce(ban_reason,''),case when should_ban then ban_expires_at else null end,auth.uid())
 on conflict(user_id) do update set status=excluded.status,reason=excluded.reason,expires_at=excluded.expires_at,updated_by=excluded.updated_by,updated_at=now();
 new_state:=jsonb_build_object('status',case when should_ban then 'banned' else 'active' end,'reason',coalesce(ban_reason,''),'expires_at',case when should_ban then ban_expires_at else null end);
 insert into public.moderation_actions(actor_id,target_user_id,action,reason,expires_at)
 values(auth.uid(),target_user,case when should_ban then 'ban' else 'unban' end,coalesce(ban_reason,''),case when should_ban then ban_expires_at else null end);
 perform private.record_admin_audit(case when should_ban then 'member_banned' else 'member_unbanned' end,'member',target_user::text,coalesce(ban_reason,'Unbanned'),old_state,new_state,'{"source":"admin_panel"}'::jsonb);
end $$;

create or replace function private.admin_grant_wallet_credit(target_user uuid,amount bigint,reason text)
returns bigint language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare new_balance bigint; old_balance bigint;
begin
 if private.get_current_role()<>'super_admin' then raise exception 'Only the system owner can grant wallet credit'; end if;
 if target_user is null or amount is null or amount<=0 then raise exception 'Credit amount must be positive'; end if;
 if char_length(coalesce(reason,''))<3 or char_length(reason)>300 then raise exception 'A reason is required'; end if;
 insert into public.wallet_accounts(user_id,balance) values(target_user,0) on conflict(user_id) do nothing;
 select balance into old_balance from public.wallet_accounts where user_id=target_user for update;
 update public.wallet_accounts set balance=balance+amount,updated_at=now() where user_id=target_user returning balance into new_balance;
 if not found then raise exception 'User wallet not found'; end if;
 insert into public.wallet_transactions(user_id,amount,transaction_type,description) values(target_user,amount,'topup',reason);
 perform private.record_admin_audit('wallet_credit_granted','wallet',target_user::text,reason,jsonb_build_object('balance',old_balance),jsonb_build_object('balance',new_balance,'delta',amount),'{"source":"admin_panel"}'::jsonb);
 return new_balance;
end $$;

create or replace function private.admin_adjust_wallet(target_user uuid,amount_delta bigint,reason text)
returns bigint language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare new_balance bigint; old_balance bigint;
begin
 if private.get_current_role()<>'super_admin' then raise exception 'Only the system owner can adjust balances'; end if;
 if target_user is null or amount_delta=0 then raise exception 'Invalid adjustment'; end if;
 if char_length(coalesce(reason,''))<3 or char_length(reason)>300 then raise exception 'A reason is required'; end if;
 insert into public.wallet_accounts(user_id,balance) values(target_user,0) on conflict(user_id) do nothing;
 select balance into old_balance from public.wallet_accounts where user_id=target_user for update;
 update public.wallet_accounts set balance=balance+amount_delta,updated_at=now() where user_id=target_user and balance+amount_delta>=0 returning balance into new_balance;
 if not found then raise exception 'Insufficient balance or user not found'; end if;
 insert into public.wallet_transactions(user_id,amount,transaction_type,description) values(target_user,amount_delta,'adjustment',reason);
 perform private.record_admin_audit('wallet_adjusted','wallet',target_user::text,reason,jsonb_build_object('balance',old_balance),jsonb_build_object('balance',new_balance,'delta',amount_delta),'{"source":"admin_panel"}'::jsonb);
 return new_balance;
end $$;

create or replace function private.admin_update_member_profile(target_user uuid,new_display_name text,change_reason text)
returns void language plpgsql security definer set search_path=''
as $$
declare old_name text;
begin
 if auth.uid() is null or not private.has_any_role(array['super_admin']) then raise exception 'SUPER_ADMIN_REQUIRED' using errcode='42501'; end if;
 if target_user is null or new_display_name is null or char_length(trim(new_display_name)) not between 2 and 40 then raise exception 'INVALID_DISPLAY_NAME' using errcode='22023'; end if;
 if change_reason is null or char_length(trim(change_reason))<3 or char_length(change_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 select display_name into old_name from public.profiles where id=target_user for update;
 if not found then raise exception 'MEMBER_NOT_FOUND' using errcode='P0002'; end if;
 update public.profiles set display_name=trim(new_display_name),updated_at=now() where id=target_user;
 perform private.record_admin_audit('member_display_name_changed','member',target_user::text,trim(change_reason),jsonb_build_object('display_name',old_name),jsonb_build_object('display_name',trim(new_display_name)),'{"source":"admin_panel"}'::jsonb);
end $$;
revoke all on function private.admin_update_member_profile(uuid,text,text) from public,anon,authenticated;
create or replace function public.admin_update_member_profile(p_user_id uuid,p_display_name text,p_reason text)
returns void language sql security invoker set search_path=''
as $$ select private.admin_update_member_profile(p_user_id,p_display_name,p_reason); $$;
revoke all on function public.admin_update_member_profile(uuid,text,text) from public,anon;
grant execute on function public.admin_update_member_profile(uuid,text,text) to authenticated;

create or replace function private.admin_delete_room(target_room uuid,delete_reason text)
returns void language plpgsql security definer set search_path=''
as $$
declare snapshot jsonb;
begin
 if auth.uid() is null or not private.has_any_role(array['admin','super_admin']) then raise exception 'ADMIN_REQUIRED' using errcode='42501'; end if;
 if delete_reason is null or char_length(trim(delete_reason))<3 or char_length(delete_reason)>1000 then raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023'; end if;
 select jsonb_build_object('room_code',room_code,'name',name,'owner_id',owner_id,'status',status,'mic_count',mic_count)
 into snapshot from public.rooms where id=target_room for update;
 if not found then raise exception 'ROOM_NOT_FOUND' using errcode='P0002'; end if;
 perform private.record_admin_audit('room_deleted','room',target_room::text,trim(delete_reason),snapshot,null,'{"source":"admin_panel","cascade":"room-related rows follow existing foreign-key rules"}'::jsonb);
 delete from public.rooms where id=target_room;
end $$;
revoke all on function private.admin_delete_room(uuid,text) from public,anon,authenticated;
create or replace function public.admin_delete_room(p_room_id uuid,p_reason text)
returns void language sql security invoker set search_path=''
as $$ select private.admin_delete_room(p_room_id,p_reason); $$;
revoke all on function public.admin_delete_room(uuid,text) from public,anon;
grant execute on function public.admin_delete_room(uuid,text) to authenticated;

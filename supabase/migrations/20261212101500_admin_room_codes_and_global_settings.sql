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

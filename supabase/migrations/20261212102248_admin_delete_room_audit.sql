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

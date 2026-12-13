create or replace function private.admin_change_member_code(target_user uuid, new_code text, change_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare old_code text;
begin
  if auth.uid() is null or not private.has_any_role(array['admin','super_admin']) then
    raise exception 'ADMIN_REQUIRED' using errcode='42501';
  end if;
  if target_user is null or new_code is null or new_code !~ '^[0-9]{8}$' then
    raise exception 'INVALID_MEMBER_CODE' using errcode='22023';
  end if;
  if change_reason is null or char_length(trim(change_reason)) < 3 or char_length(change_reason) > 1000 then
    raise exception 'CHANGE_REASON_REQUIRED' using errcode='22023';
  end if;
  select user_code into old_code from public.profiles where id=target_user for update;
  if not found then raise exception 'MEMBER_NOT_FOUND' using errcode='P0002'; end if;
  if exists(select 1 from public.profiles where user_code=new_code and id<>target_user) then
    raise exception 'MEMBER_CODE_ALREADY_USED' using errcode='23505';
  end if;
  update public.profiles set user_code=new_code where id=target_user;
  perform private.record_admin_audit(
    'member_code_changed','member',target_user::text,trim(change_reason),
    jsonb_build_object('user_code',old_code),jsonb_build_object('user_code',new_code),
    jsonb_build_object('source','admin_panel')
  );
end;
$$;
revoke all on function private.admin_change_member_code(uuid,text,text) from public,anon,authenticated;
create or replace function public.admin_change_member_code(p_user_id uuid,p_new_code text,p_reason text)
returns void language sql security invoker set search_path=''
as $$ select private.admin_change_member_code(p_user_id,p_new_code,p_reason); $$;
revoke all on function public.admin_change_member_code(uuid,text,text) from public,anon;
grant execute on function public.admin_change_member_code(uuid,text,text) to authenticated;

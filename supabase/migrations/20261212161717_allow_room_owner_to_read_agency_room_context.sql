create or replace function public.get_my_agency_room_context(p_room_id uuid)
returns jsonb language plpgsql security definer
set search_path='pg_catalog','public','private'
as $$
declare v_agency uuid; v_role text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  v_agency:=private.agency_for_room(p_room_id);
  if v_agency is null then return jsonb_build_object('agency_id',null,'role','member'); end if;
  if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=auth.uid())
     and not exists(select 1 from public.rooms where id=p_room_id and owner_id=auth.uid())
     and not exists(select 1 from public.agencies where id=v_agency and owner_id=auth.uid()) then
    raise exception 'Room access required';
  end if;
  v_role:=coalesce(private.agency_role_for_room(p_room_id,auth.uid()),'member');
  return jsonb_build_object('agency_id',v_agency,'role',v_role);
end $$;
revoke all on function public.get_my_agency_room_context(uuid) from public,anon;
grant execute on function public.get_my_agency_room_context(uuid) to authenticated;
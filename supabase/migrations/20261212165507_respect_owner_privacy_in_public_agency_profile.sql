create or replace function public.get_public_agency_profile(p_agency_id uuid)
returns jsonb language plpgsql security definer
set search_path='pg_catalog','public'
as $$
declare v_agency record; v_owner jsonb; v_members jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select id,name,agency_number,avatar_url,background_url,bio,created_at,owner_id
    into v_agency from public.agencies where id=p_agency_id and status='active';
  if not found then raise exception 'Agency not found'; end if;
  select jsonb_build_object(
    'user_id',d.user_id,'user_code',d.user_code,'display_name',d.display_name,
    'avatar_url',case when coalesce(d.is_private,false) then null else d.avatar_url end,
    'is_private',d.is_private
  ) into v_owner from public.member_directory d where d.user_id=v_agency.owner_id;
  select coalesce(jsonb_agg(jsonb_build_object(
    'user_id',m.host_id,'user_code',d.user_code,'display_name',d.display_name,
    'avatar_url',case when coalesce(d.is_private,false) then null else d.avatar_url end,
    'is_private',coalesce(d.is_private,false)
  ) order by coalesce(d.display_name,'')), '[]'::jsonb)
  into v_members
  from public.agency_memberships m
  left join public.member_directory d on d.user_id=m.host_id
  where m.agency_id=p_agency_id and m.status='active';
  return jsonb_build_object(
    'agency',jsonb_build_object(
      'id',v_agency.id,'name',v_agency.name,'agency_number',v_agency.agency_number,
      'avatar_url',v_agency.avatar_url,'background_url',v_agency.background_url,
      'bio',v_agency.bio,'created_at',v_agency.created_at,'owner_id',v_agency.owner_id
    ),
    'owner',v_owner,'members',v_members,'member_count',jsonb_array_length(v_members)
  );
end $$;
revoke all on function public.get_public_agency_profile(uuid) from public,anon;
grant execute on function public.get_public_agency_profile(uuid) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('agency-assets','agency-assets',true,8388608,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=8388608,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists agency_assets_upload_owner on storage.objects;
create policy agency_assets_upload_owner on storage.objects for insert to authenticated with check(
 bucket_id='agency-assets' and (storage.foldername(name))[1]=(select auth.uid())::text
);
drop policy if exists agency_assets_update_owner on storage.objects;
create policy agency_assets_update_owner on storage.objects for update to authenticated using(
 bucket_id='agency-assets' and (storage.foldername(name))[1]=(select auth.uid())::text
) with check(bucket_id='agency-assets' and (storage.foldername(name))[1]=(select auth.uid())::text);
create or replace function public.update_agency_profile(p_name text,p_bio text,p_avatar_url text,p_background_url text)
returns void language plpgsql security definer set search_path='pg_catalog','public'
as $$
begin
 if char_length(btrim(coalesce(p_name,''))) not between 2 and 80 then raise exception 'Agency name must be 2 to 80 characters'; end if;
 if char_length(coalesce(p_bio,''))>1500 then raise exception 'Agency bio is too long'; end if;
 update public.agencies set name=btrim(p_name),bio=btrim(coalesce(p_bio,'')),
 avatar_url=nullif(btrim(coalesce(p_avatar_url,'')),''),background_url=nullif(btrim(coalesce(p_background_url,'')),''),
 updated_at=now() where owner_id=auth.uid();
 if not found then raise exception 'Agency owner not found'; end if;
end $$;
revoke all on function public.update_agency_profile(text,text,text,text) from public,anon;
grant execute on function public.update_agency_profile(text,text,text,text) to authenticated;

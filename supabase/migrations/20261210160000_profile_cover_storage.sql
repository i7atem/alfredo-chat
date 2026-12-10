-- Private ownership path, publicly readable profile cover images.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('profile-covers','profile-covers',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Profile covers are publicly readable" on storage.objects;
create policy "Profile covers are publicly readable" on storage.objects
for select using (bucket_id='profile-covers');

drop policy if exists "Users upload their own profile covers" on storage.objects;
create policy "Users upload their own profile covers" on storage.objects
for insert to authenticated with check (
 bucket_id='profile-covers' and (storage.foldername(name))[1]=auth.uid()::text
);

drop policy if exists "Users update their own profile covers" on storage.objects;
create policy "Users update their own profile covers" on storage.objects
for update to authenticated using (
 bucket_id='profile-covers' and (storage.foldername(name))[1]=auth.uid()::text
) with check (
 bucket_id='profile-covers' and (storage.foldername(name))[1]=auth.uid()::text
);

drop policy if exists "Users delete their own profile covers" on storage.objects;
create policy "Users delete their own profile covers" on storage.objects
for delete to authenticated using (
 bucket_id='profile-covers' and (storage.foldername(name))[1]=auth.uid()::text
);

-- Alfredo profile preferences and avatar storage.
alter table public.profiles
  add column if not exists theme_mode text not null default 'dark',
  add column if not exists app_language text not null default 'ar',
  add column if not exists support_level integer not null default 1,
  add column if not exists vip_level integer not null default 1,
  add column if not exists notifications_enabled boolean not null default true,
  add column if not exists sound_effects_enabled boolean not null default true,
  add column if not exists show_online_status boolean not null default true,
  add column if not exists private_profile boolean not null default false;

alter table public.profiles
  drop constraint if exists profiles_theme_mode_check,
  add constraint profiles_theme_mode_check check (theme_mode in ('dark','light','system')),
  drop constraint if exists profiles_app_language_check,
  add constraint profiles_app_language_check check (app_language in ('ar','en'));

create or replace function public.set_my_theme(p_theme text, p_language text)
returns void
language plpgsql
security invoker
set search_path = pg_catalog, public
as $$
begin
  if p_theme not in ('dark','light','system') then
    raise exception 'Invalid theme mode';
  end if;
  if p_language not in ('ar','en') then
    raise exception 'Invalid app language';
  end if;
  update public.profiles
     set theme_mode = p_theme,
         app_language = p_language,
         updated_at = now()
   where id = auth.uid();
  if not found then raise exception 'Profile not found'; end if;
end;
$$;
revoke all on function public.set_my_theme(text,text) from public, anon;
grant execute on function public.set_my_theme(text,text) to authenticated;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('avatars','avatars',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Avatar images are publicly readable" on storage.objects;
create policy "Avatar images are publicly readable" on storage.objects
for select using (bucket_id='avatars');

drop policy if exists "Users upload their own avatars" on storage.objects;
create policy "Users upload their own avatars" on storage.objects
for insert to authenticated with check (
  bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text
);

drop policy if exists "Users update their own avatars" on storage.objects;
create policy "Users update their own avatars" on storage.objects
for update to authenticated using (
  bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text
) with check (
  bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text
);

drop policy if exists "Users delete their own avatars" on storage.objects;
create policy "Users delete their own avatars" on storage.objects
for delete to authenticated using (
  bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text
);

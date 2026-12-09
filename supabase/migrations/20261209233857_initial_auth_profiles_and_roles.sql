create schema if not exists private;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  user_code varchar(8) not null unique,
  display_name text,
  country_iso char(2),
  country_calling_code varchar(6),
  phone_e164 text,
  date_of_birth date,
  bio text not null default '',
  avatar_url text,
  cover_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_user_code_format check (user_code ~ '^[0-9]{8}$'),
  constraint profiles_country_iso_format check (country_iso is null or country_iso ~ '^[A-Z]{2}$')
);

create table if not exists private.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'member'
    check (role in ('member', 'support', 'admin', 'super_admin')),
  created_at timestamptz not null default now()
);

create or replace function private.generate_unique_user_code()
returns varchar(8)
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare candidate varchar(8);
begin
  loop
    candidate := lpad((floor(random() * 90000000)::bigint + 10000000)::text, 8, '0');
    exit when not exists (select 1 from public.profiles where user_code = candidate);
  end loop;
  return candidate;
end;
$$;
revoke all on function private.generate_unique_user_code() from public, anon, authenticated;

create or replace function private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, private
as $$
declare dob date;
begin
  begin
    dob := nullif(new.raw_user_meta_data ->> 'date_of_birth', '')::date;
  exception when others then
    dob := null;
  end;
  insert into public.profiles (id, user_code, display_name, country_iso, country_calling_code, phone_e164, date_of_birth)
  values (
    new.id,
    private.generate_unique_user_code(),
    nullif(new.raw_user_meta_data ->> 'display_name', ''),
    nullif(upper(new.raw_user_meta_data ->> 'country_iso'), ''),
    nullif(new.raw_user_meta_data ->> 'country_calling_code', ''),
    nullif(new.phone, ''),
    dob
  )
  on conflict (id) do nothing;
  insert into private.user_roles (user_id, role)
  values (new.id, 'member')
  on conflict (user_id) do nothing;
  return new;
end;
$$;
revoke all on function private.handle_new_auth_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created_alfredo on auth.users;
create trigger on_auth_user_created_alfredo after insert on auth.users
for each row execute function private.handle_new_auth_user();

create or replace function public.set_profile_updated_at()
returns trigger language plpgsql set search_path = pg_catalog
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
revoke all on function public.set_profile_updated_at() from public, anon, authenticated;
drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at before update on public.profiles
for each row execute function public.set_profile_updated_at();

alter table public.profiles enable row level security;
drop policy if exists "Users can read own profile" on public.profiles;
create policy "Users can read own profile" on public.profiles for select to authenticated
using ((select auth.uid()) = id);
drop policy if exists "Users can update own editable profile fields" on public.profiles;
create policy "Users can update own editable profile fields" on public.profiles for update to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name, bio, avatar_url, cover_url) on public.profiles to authenticated;
grant usage on schema public to authenticated;

alter table private.user_roles enable row level security;
revoke all on private.user_roles from public, anon, authenticated;

-- Enforce cosmetic ownership in the database, not only in the Flutter UI.
create or replace function private.enforce_profile_frame_ownership()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare actor uuid := auth.uid();
begin
  if new.profile_frame is not distinct from old.profile_frame then return new; end if;
  if actor is null or private.has_any_role(array['admin','super_admin']) then return new; end if;
  if actor <> new.id then raise exception 'You can only change your own profile frame'; end if;
  if coalesce(new.profile_frame,'default') in ('default','none','') then return new; end if;
  if not exists (
    select 1 from public.user_inventory ui
    join public.store_items si on si.id=ui.item_id
    where ui.user_id=actor and si.category='profile_frame' and si.asset_key=new.profile_frame
  ) then raise exception 'Profile frame is not owned'; end if;
  return new;
end;
$function$;

create or replace function private.enforce_room_cosmetic_ownership()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare actor uuid := auth.uid();
begin
  if new.background_key is not distinct from old.background_key
     and new.mic_frame is not distinct from old.mic_frame then return new; end if;
  if actor is null or private.has_any_role(array['admin','super_admin']) then return new; end if;
  if actor <> new.owner_id then raise exception 'Only the room owner can change room cosmetics'; end if;

  if new.background_key is distinct from old.background_key
     and coalesce(new.background_key,'aurora') not in ('aurora','default','none')
     and not exists (
       select 1 from public.user_inventory ui
       join public.store_items si on si.id=ui.item_id
       where ui.user_id=new.owner_id and si.category='room_background' and si.asset_key=new.background_key
     ) then
    raise exception 'Room background is not owned';
  end if;

  if new.mic_frame is distinct from old.mic_frame
     and coalesce(new.mic_frame,'default') not in ('default','none','')
     and not exists (
       select 1 from public.user_inventory ui
       join public.store_items si on si.id=ui.item_id
       where ui.user_id=new.owner_id and si.category='mic_frame' and si.asset_key=new.mic_frame
     ) then
    raise exception 'Microphone frame is not owned';
  end if;
  return new;
end;
$function$;

create or replace function private.enforce_post_background_ownership()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare actor uuid := auth.uid();
begin
  new.background_key := coalesce(new.background_key,'none');
  if new.background_key='none' then return new; end if;
  if actor is null or private.has_any_role(array['admin','super_admin']) then return new; end if;
  if actor <> new.author_id then raise exception 'You can only style your own posts'; end if;
  if not exists (
    select 1 from public.user_inventory ui
    join public.store_items si on si.id=ui.item_id
    where ui.user_id=actor and si.category='post_background' and si.asset_key=new.background_key
  ) then raise exception 'Post background is not owned'; end if;
  return new;
end;
$function$;

drop trigger if exists profiles_cosmetic_inventory_guard on public.profiles;
create trigger profiles_cosmetic_inventory_guard
before update of profile_frame on public.profiles
for each row execute function private.enforce_profile_frame_ownership();

drop trigger if exists rooms_cosmetic_inventory_guard on public.rooms;
create trigger rooms_cosmetic_inventory_guard
before update of background_key,mic_frame on public.rooms
for each row execute function private.enforce_room_cosmetic_ownership();

drop trigger if exists posts_background_inventory_guard on public.posts;
create trigger posts_background_inventory_guard
before insert or update of background_key on public.posts
for each row execute function private.enforce_post_background_ownership();

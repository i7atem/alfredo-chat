create or replace function private.enforce_profile_frame_ownership_with_animated()
returns trigger language plpgsql security definer set search_path=pg_catalog,public,private
as $function$
declare actor uuid:=auth.uid();
begin
 if new.profile_frame is not distinct from old.profile_frame then return new; end if;
 if actor is null or private.has_any_role(array['admin','super_admin']) then return new; end if;
 if actor<>new.id then raise exception 'You can only change your own profile frame'; end if;
 if coalesce(new.profile_frame,'default') in ('default','none','') then return new; end if;
 if not exists(select 1 from public.user_inventory ui join public.store_items si on si.id=ui.item_id where ui.user_id=actor and si.category in ('profile_frame','animated_profile_frame') and si.asset_key=new.profile_frame) then raise exception 'Profile frame is not owned'; end if;
 return new;
end; $function$;
drop trigger if exists profiles_cosmetic_inventory_guard on public.profiles;
create trigger profiles_cosmetic_inventory_guard before update of profile_frame on public.profiles for each row execute function private.enforce_profile_frame_ownership_with_animated();

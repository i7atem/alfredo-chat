alter table public.rooms drop constraint if exists rooms_background_key_allowed;
alter table public.rooms add constraint rooms_background_key_allowed check(background_key = any(array['aurora','mountains','night_sky','ocean','forest','desert','city','purple','lake','galaxy','room_animated_aurora','room_animated_galaxy']::text[]));
create or replace function private.equip_store_item(p_item_id uuid,p_slot text)
returns void language plpgsql security definer set search_path=pg_catalog,public,private
as $function$
declare buyer uuid:=auth.uid(); item public.store_items%rowtype;
begin
 if buyer is null then raise exception 'Authentication required'; end if;
 if p_slot not in ('profile_frame','entrance_effect','animated_name','identity_card','room_background','mic_effect','achievement_badge') then raise exception 'Invalid cosmetic slot'; end if;
 select s.* into item from public.store_items s join public.user_inventory ui on ui.item_id=s.id where s.id=p_item_id and ui.user_id=buyer for share of s;
 if not found then raise exception 'Cosmetic is not owned'; end if;
 if not (
  (p_slot='profile_frame' and item.category in ('profile_frame','animated_profile_frame')) or
  (p_slot='entrance_effect' and item.category='entrance_effect') or
  (p_slot='animated_name' and item.category='animated_name') or
  (p_slot='identity_card' and item.category='identity_card') or
  (p_slot='room_background' and item.category in ('room_background','animated_room_background')) or
  (p_slot='mic_effect' and item.category in ('mic_frame','mic_effect')) or
  (p_slot='achievement_badge' and item.category='achievement_badge')
 ) then raise exception 'Item does not fit this cosmetic slot'; end if;
 insert into public.user_cosmetic_loadout(user_id,slot,item_id,updated_at) values(buyer,p_slot,p_item_id,now())
 on conflict(user_id,slot) do update set item_id=excluded.item_id,updated_at=now();
 if p_slot='profile_frame' then update public.profiles set profile_frame=item.asset_key,updated_at=now() where id=buyer; end if;
end; $function$;

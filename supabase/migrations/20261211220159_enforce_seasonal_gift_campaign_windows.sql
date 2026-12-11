create or replace function private.enforce_seasonal_gift_window()
returns trigger language plpgsql security definer set search_path=pg_catalog,public,private
as $function$
declare gift_row public.gifts%rowtype;
begin
  select * into gift_row from public.gifts where id=new.gift_id for share;
  if not found then raise exception 'Gift is unavailable'; end if;
  if gift_row.is_seasonal and (
    gift_row.is_active is not true
    or (gift_row.starts_at is not null and now()<gift_row.starts_at)
    or (gift_row.ends_at is not null and now()>=gift_row.ends_at)
  ) then raise exception 'Seasonal gift is outside its campaign window'; end if;
  return new;
end; $function$;
revoke all on function private.enforce_seasonal_gift_window() from public,anon,authenticated;
drop trigger if exists enforce_seasonal_gift_window on public.gift_events;
create trigger enforce_seasonal_gift_window before insert on public.gift_events
for each row execute function private.enforce_seasonal_gift_window();

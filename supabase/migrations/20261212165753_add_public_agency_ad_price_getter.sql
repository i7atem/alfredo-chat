create or replace function public.get_agency_ad_price()
returns bigint language sql stable security definer
set search_path='pg_catalog','public'
as $$
  select coalesce(
    (select (s.value->>'amount')::bigint from public.app_settings s where s.key='agency_ad_price_coins'),
    100::bigint
  );
$$;
revoke all on function public.get_agency_ad_price() from public,anon;
grant execute on function public.get_agency_ad_price() to authenticated;
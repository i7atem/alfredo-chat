create or replace function public.moderate_agency_ad_report(p_report_id uuid,p_action text,p_reason text default '')
returns void language plpgsql security definer set search_path='pg_catalog','public','private'
as $$
declare v_report public.agency_ad_reports%rowtype; v_ad public.agency_ads%rowtype;
begin
  if not private.has_admin_permission('agencies_manage') then raise exception 'Agency management permission required'; end if;
  if p_action not in ('dismiss','reviewed','suspend','remove','restore') then raise exception 'Invalid report action'; end if;
  select * into v_report from public.agency_ad_reports where id=p_report_id for update;
  if not found then raise exception 'Ad report not found'; end if;
  select * into v_ad from public.agency_ads where id=v_report.ad_id for update;
  if not found then raise exception 'Ad not found'; end if;
  if p_action in ('suspend','remove') and char_length(btrim(coalesce(p_reason,'')))<3 then
    raise exception 'A reason is required for ad moderation';
  end if;
  if p_action in ('suspend','remove','restore') then
    update public.agency_ads set
      status=case p_action when 'suspend' then 'suspended' when 'remove' then 'removed' else 'published' end,
      suspended_at=case when p_action='suspend' then now() else null end,
      suspended_by=case when p_action='suspend' then auth.uid() else null end,
      suspension_reason=case when p_action='suspend' then left(btrim(p_reason),500) else '' end
    where id=v_ad.id;
  end if;
  if p_action in ('suspend','remove') then
    insert into public.wallet_transactions(user_id,amount,transaction_type,reference_id,description)
    values(v_ad.advertiser_id,0,'agency_ad_confiscated',v_ad.id,'مصادرة تكلفة إعلان مخالف (العملات غير مستردة)');
  end if;
  update public.agency_ad_reports set
    status=case p_action when 'dismiss' then 'dismissed' when 'suspend' then 'actioned' when 'remove' then 'actioned' else 'reviewed' end,
    reviewed_at=now(),reviewed_by=auth.uid()
  where id=v_report.id;
end $$;
revoke all on function public.moderate_agency_ad_report(uuid,text,text) from public,anon;
grant execute on function public.moderate_agency_ad_report(uuid,text,text) to authenticated;
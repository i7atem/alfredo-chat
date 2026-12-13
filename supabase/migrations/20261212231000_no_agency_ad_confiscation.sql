-- Suspending/removing an agency ad does not refund the publication fee,
-- and does not impose any additional coin confiscation. The ad row itself
-- retains moderation status/reason for administrative review.

create or replace function public.moderate_agency_ad(
  p_ad_id uuid,
  p_action text,
  p_reason text default ''
)
returns void
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare
  v_ad public.agency_ads%rowtype;
begin
  if not private.has_admin_permission('agencies_manage') then
    raise exception 'Agency management permission required';
  end if;
  select * into v_ad from public.agency_ads where id=p_ad_id for update;
  if not found then raise exception 'Ad not found'; end if;
  if p_action not in ('suspend','remove','restore') then
    raise exception 'Invalid action';
  end if;
  if p_action in ('suspend','remove') and char_length(btrim(coalesce(p_reason,'')))<3 then
    raise exception 'A moderation reason is required';
  end if;

  update public.agency_ads
  set status=case p_action when 'suspend' then 'suspended' when 'remove' then 'removed' else 'published' end,
      suspended_at=case when p_action='suspend' then now() else null end,
      suspended_by=case when p_action='suspend' then auth.uid() else null end,
      suspension_reason=case when p_action in ('suspend','remove') then left(btrim(p_reason),500) else '' end
  where id=p_ad_id;

  -- Publication coins remain charged. No refund and no additional confiscation.
end
$function$;

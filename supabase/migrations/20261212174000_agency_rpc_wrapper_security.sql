-- Keep exposed RPC wrappers invoker-security; the private implementations remain guarded SECURITY DEFINER routines.
create or replace function public.submit_agency_application(p_agency_name text,p_phone_e164 text,p_id_document_path text)
returns uuid language sql security invoker set search_path='pg_catalog','private'
as $$ select private.submit_agency_application(p_agency_name,p_phone_e164,p_id_document_path); $$;
create or replace function public.review_agency_application(p_application_id uuid,p_approve boolean,p_review_note text default '')
returns uuid language sql security invoker set search_path='pg_catalog','private'
as $$ select private.review_agency_application(p_application_id,p_approve,p_review_note); $$;
create or replace function public.request_agency_membership(p_agency_id uuid)
returns uuid language sql security invoker set search_path='pg_catalog','private'
as $$ select private.request_agency_membership(p_agency_id); $$;
create or replace function public.decide_agency_membership(p_membership_id uuid,p_approve boolean)
returns void language sql security invoker set search_path='pg_catalog','private'
as $$ select private.decide_agency_membership(p_membership_id,p_approve); $$;

grant usage on schema private to authenticated;
grant execute on function private.submit_agency_application(text,text,text) to authenticated;
grant execute on function private.review_agency_application(uuid,boolean,text) to authenticated;
grant execute on function private.request_agency_membership(uuid) to authenticated;
grant execute on function private.decide_agency_membership(uuid,boolean) to authenticated;
revoke all on function public.submit_agency_application(text,text,text) from public,anon;
revoke all on function public.review_agency_application(uuid,boolean,text) from public,anon;
revoke all on function public.request_agency_membership(uuid) from public,anon;
revoke all on function public.decide_agency_membership(uuid,boolean) from public,anon;
grant execute on function public.submit_agency_application(text,text,text) to authenticated;
grant execute on function public.review_agency_application(uuid,boolean,text) to authenticated;
grant execute on function public.request_agency_membership(uuid) to authenticated;
grant execute on function public.decide_agency_membership(uuid,boolean) to authenticated;

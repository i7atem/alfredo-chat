-- Apply the same one-hour post-exit cooldown to opening an agency,
-- not only to joining an existing one. Re-check when an administrator approves.

create or replace function private.submit_agency_application(
  p_agency_name text,
  p_phone_e164 text,
  p_id_document_path text
)
returns uuid
language plpgsql
security definer
set search_path to 'pg_catalog','public','private','storage'
as $function$
declare
  v_user uuid := auth.uid();
  v_id uuid;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if private.is_user_banned(v_user) then raise exception 'Account restricted'; end if;
  if exists(select 1 from public.agencies where owner_id=v_user) then
    raise exception 'You already own an agency';
  end if;
  if exists(select 1 from public.agency_memberships where host_id=v_user and status='active') then
    raise exception 'Leave your current agency before opening your own agency';
  end if;
  if exists(select 1 from public.agency_exit_requests where host_id=v_user and status='approved' and decided_at>now()-interval '1 hour') then
    raise exception 'You must wait one hour after leaving an agency before opening another';
  end if;
  if not exists(select 1 from public.rooms where owner_id=v_user) then
    raise exception 'Create your personal room before applying for an agency';
  end if;
  if char_length(btrim(coalesce(p_agency_name,''))) not between 2 and 80 then
    raise exception 'Agency name must be 2 to 80 characters';
  end if;
  if char_length(coalesce(p_phone_e164,'')) not between 7 and 20 then
    raise exception 'Enter a valid phone number';
  end if;
  if p_id_document_path is null or split_part(p_id_document_path,'/',1)<>v_user::text then
    raise exception 'Invalid identity document path';
  end if;
  if not exists(select 1 from storage.objects where bucket_id='agency-verification-docs' and name=p_id_document_path) then
    raise exception 'Identity document was not uploaded';
  end if;

  insert into public.agency_applications(applicant_id,agency_name,phone_e164,id_document_path)
  values(v_user,btrim(p_agency_name),btrim(p_phone_e164),p_id_document_path)
  returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'You already have a pending agency application';
end
$function$;

create or replace function private.review_agency_application(
  p_application_id uuid,
  p_approve boolean,
  p_review_note text default ''
)
returns uuid
language plpgsql
security definer
set search_path to 'pg_catalog','public','private'
as $function$
declare
  v_actor uuid := auth.uid();
  v_app public.agency_applications%rowtype;
  v_agency uuid;
  v_chat uuid;
  v_room public.rooms%rowtype;
begin
  if v_actor is null or not private.has_admin_permission('agencies_manage') then
    raise exception 'Agency management permission required';
  end if;

  select * into v_app
  from public.agency_applications
  where id = p_application_id
  for update;

  if not found or v_app.status <> 'pending' then
    raise exception 'Pending application not found';
  end if;

  if p_approve then
    if exists(select 1 from public.agencies where owner_id = v_app.applicant_id) then
      raise exception 'Applicant already owns an agency';
    end if;
    if exists(select 1 from public.agency_memberships where host_id=v_app.applicant_id and status='active') then
      raise exception 'Applicant must leave their current agency before approval';
    end if;
    if exists(select 1 from public.agency_exit_requests where host_id=v_app.applicant_id and status='approved' and decided_at>now()-interval '1 hour') then
      raise exception 'Applicant must wait one hour after leaving an agency before approval';
    end if;

    select * into v_room
    from public.rooms
    where owner_id = v_app.applicant_id
    for update;

    if not found then
      raise exception 'Applicant must create their personal room before agency approval';
    end if;

    insert into public.agencies(owner_id, name, avatar_url, phone_e164, application_id)
    values(v_app.applicant_id, v_app.agency_name, v_room.cover_url, v_app.phone_e164, v_app.id)
    returning id into v_agency;

    update public.rooms
       set name = v_app.agency_name,
           updated_at = now()
     where id = v_room.id;

    insert into public.conversations(is_group, title, created_by, agency_id)
    values(true, 'وكالة ' || v_app.agency_name, v_app.applicant_id, v_agency)
    returning id into v_chat;

    insert into public.conversation_members(conversation_id, user_id)
    values(v_chat, v_app.applicant_id);

    update public.agency_applications
       set status = 'approved',
           review_note = left(coalesce(p_review_note, ''), 500),
           reviewed_by = v_actor,
           reviewed_at = now()
     where id = v_app.id;

    perform private.record_admin_audit(
      'agency_application_approved',
      'agency',
      v_agency::text,
      coalesce(nullif(btrim(p_review_note), ''), 'Agency application approved'),
      jsonb_build_object('application_id', v_app.id, 'applicant_id', v_app.applicant_id),
      jsonb_build_object(
        'agency_name', v_app.agency_name,
        'owner_id', v_app.applicant_id,
        'room_id', v_room.id,
        'room_code', v_room.room_code
      ),
      jsonb_build_object('source', 'admin_panel', 'room_became_agency', true)
    );
    return v_agency;
  else
    if char_length(btrim(coalesce(p_review_note, ''))) < 3 then
      raise exception 'A rejection reason is required';
    end if;
    update public.agency_applications
       set status = 'rejected',
           review_note = left(btrim(p_review_note), 500),
           reviewed_by = v_actor,
           reviewed_at = now()
     where id = v_app.id;
    perform private.record_admin_audit(
      'agency_application_rejected',
      'agency_application',
      v_app.id::text,
      btrim(p_review_note),
      jsonb_build_object('status', 'pending'),
      jsonb_build_object('status', 'rejected', 'applicant_id', v_app.applicant_id),
      jsonb_build_object('source', 'admin_panel')
    );
    return null;
  end if;
end;
$function$;

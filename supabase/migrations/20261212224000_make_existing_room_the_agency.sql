-- A room is the agency itself. Keep the agency's public name and avatar
-- aligned with its owner's existing room, without linking them to profile edits.

create or replace function private.sync_agency_identity_from_room()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public'
as $function$
begin
  update public.agencies
     set name = new.name,
         avatar_url = new.cover_url,
         updated_at = now()
   where owner_id = new.owner_id
     and (name is distinct from new.name or avatar_url is distinct from new.cover_url);
  return new;
end;
$function$;

drop trigger if exists rooms_sync_agency_identity on public.rooms;
create trigger rooms_sync_agency_identity
after update of name, cover_url on public.rooms
for each row execute function private.sync_agency_identity_from_room();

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

    select * into v_room
    from public.rooms
    where owner_id = v_app.applicant_id
    for update;

    if not found then
      raise exception 'Applicant must create their personal room before agency approval';
    end if;

    -- The existing room becomes the agency room. No new room or room ID is created.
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

create or replace function public.update_agency_profile(
  p_name text,
  p_bio text,
  p_avatar_url text,
  p_background_url text
)
returns void
language plpgsql
security definer
set search_path to 'pg_catalog','public'
as $function$
begin
  if char_length(btrim(coalesce(p_name, ''))) not between 2 and 80 then
    raise exception 'Agency name must be 2 to 80 characters';
  end if;
  if char_length(coalesce(p_bio, '')) > 1500 then
    raise exception 'Agency bio is too long';
  end if;

  update public.agencies
     set name = btrim(p_name),
         bio = btrim(coalesce(p_bio, '')),
         avatar_url = nullif(btrim(coalesce(p_avatar_url, '')), ''),
         background_url = nullif(btrim(coalesce(p_background_url, '')), ''),
         updated_at = now()
   where owner_id = auth.uid();

  if not found then
    raise exception 'Agency owner not found';
  end if;

  -- The agency name and image are the same fields as the owner's existing room.
  update public.rooms
     set name = btrim(p_name),
         cover_url = nullif(btrim(coalesce(p_avatar_url, '')), ''),
         updated_at = now()
   where owner_id = auth.uid();
end;
$function$;

create table public.admin_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 2 and 120),
  body text not null check (char_length(btrim(body)) between 2 and 1800),
  severity text not null default 'info' check (severity in ('info','important','urgent')),
  is_published boolean not null default false,
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint admin_announcements_valid_window check (ends_at is null or starts_at is null or ends_at > starts_at)
);

create index admin_announcements_live_idx
  on public.admin_announcements (is_published, starts_at desc, ends_at);

alter table public.admin_announcements enable row level security;
grant select, insert, update, delete on public.admin_announcements to authenticated;

create policy "Authenticated users can read active admin announcements"
on public.admin_announcements for select to authenticated
using (
  (
    is_published = true
    and (starts_at is null or starts_at <= now())
    and (ends_at is null or ends_at > now())
  )
  or (select private.has_any_role(array['admin','super_admin']))
);

create policy "Admins can create admin announcements"
on public.admin_announcements for insert to authenticated
with check (
  (select private.has_any_role(array['admin','super_admin']))
  and created_by = (select auth.uid())
);

create policy "Admins can update admin announcements"
on public.admin_announcements for update to authenticated
using ((select private.has_any_role(array['admin','super_admin'])))
with check ((select private.has_any_role(array['admin','super_admin'])));

create policy "Admins can delete admin announcements"
on public.admin_announcements for delete to authenticated
using ((select private.has_any_role(array['admin','super_admin'])));

create or replace function private.audit_admin_announcement_changes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before jsonb;
  v_after jsonb;
  v_id text;
  v_action text;
begin
  if tg_op = 'INSERT' then
    v_after := to_jsonb(new);
    v_id := new.id::text;
    v_action := 'announcement_created';
  elsif tg_op = 'UPDATE' then
    v_before := to_jsonb(old);
    v_after := to_jsonb(new);
    v_id := new.id::text;
    v_action := case
      when old.is_published is distinct from new.is_published and new.is_published then 'announcement_published'
      when old.is_published is distinct from new.is_published and not new.is_published then 'announcement_unpublished'
      else 'announcement_updated'
    end;
  else
    v_before := to_jsonb(old);
    v_id := old.id::text;
    v_action := 'announcement_deleted';
  end if;

  perform private.record_admin_audit(
    v_action,
    'admin_announcement',
    v_id,
    '',
    v_before,
    v_after,
    jsonb_build_object('title', coalesce(new.title, old.title), 'severity', coalesce(new.severity, old.severity))
  );

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

create trigger admin_announcements_audit
after insert or update or delete on public.admin_announcements
for each row execute function private.audit_admin_announcement_changes();

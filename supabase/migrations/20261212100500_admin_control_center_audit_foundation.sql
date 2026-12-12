-- Admin control center: append-only audit foundation.
create table if not exists public.admin_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id) on delete restrict,
  action_key text not null check (char_length(action_key) between 2 and 100),
  entity_type text not null check (char_length(entity_type) between 2 and 80),
  entity_id text,
  reason text not null default '' check (char_length(reason) <= 1000),
  before_data jsonb,
  after_data jsonb,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists admin_audit_logs_created_at_idx on public.admin_audit_logs (created_at desc);
create index if not exists admin_audit_logs_actor_created_idx on public.admin_audit_logs (actor_id, created_at desc);
create index if not exists admin_audit_logs_entity_idx on public.admin_audit_logs (entity_type, entity_id, created_at desc);
alter table public.admin_audit_logs enable row level security;
revoke all on public.admin_audit_logs from anon, authenticated;
grant select on public.admin_audit_logs to authenticated;
drop policy if exists admin_audit_logs_read_admins on public.admin_audit_logs;
create policy admin_audit_logs_read_admins on public.admin_audit_logs
for select to authenticated
using (private.has_any_role(array['admin','super_admin']));

create or replace function private.record_admin_audit(
  p_action_key text,
  p_entity_type text,
  p_entity_id text default null,
  p_reason text default '',
  p_before_data jsonb default null,
  p_after_data jsonb default null,
  p_metadata jsonb default '{}'::jsonb
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_id uuid;
begin
  if v_actor is null or not private.has_any_role(array['admin','super_admin']) then
    raise exception 'ADMIN_REQUIRED' using errcode = '42501';
  end if;
  if p_action_key is null or char_length(trim(p_action_key)) not between 2 and 100
     or p_entity_type is null or char_length(trim(p_entity_type)) not between 2 and 80 then
    raise exception 'INVALID_AUDIT_EVENT' using errcode = '22023';
  end if;
  insert into public.admin_audit_logs(
    actor_id, action_key, entity_type, entity_id, reason,
    before_data, after_data, metadata
  ) values (
    v_actor, trim(p_action_key), trim(p_entity_type), nullif(trim(p_entity_id),''),
    coalesce(p_reason,''), p_before_data, p_after_data, coalesce(p_metadata,'{}'::jsonb)
  ) returning id into v_id;
  return v_id;
end;
$$;
revoke all on function private.record_admin_audit(text,text,text,text,jsonb,jsonb,jsonb) from public, anon, authenticated;

create or replace function public.admin_record_audit(
  p_action_key text,
  p_entity_type text,
  p_entity_id text default null,
  p_reason text default '',
  p_before_data jsonb default null,
  p_after_data jsonb default null,
  p_metadata jsonb default '{}'::jsonb
) returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.record_admin_audit(
    p_action_key, p_entity_type, p_entity_id, p_reason,
    p_before_data, p_after_data, p_metadata
  );
$$;
revoke all on function public.admin_record_audit(text,text,text,text,jsonb,jsonb,jsonb) from public, anon;
grant execute on function public.admin_record_audit(text,text,text,text,jsonb,jsonb,jsonb) to authenticated;

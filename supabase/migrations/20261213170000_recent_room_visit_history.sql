-- Persistent recently visited rooms for the home "ذات صلة" tab.
create table if not exists public.room_visit_history (
  user_id uuid not null references auth.users(id) on delete cascade,
  room_id uuid not null references public.rooms(id) on delete cascade,
  last_visited_at timestamptz not null default now(),
  visit_count integer not null default 1 check (visit_count > 0),
  primary key (user_id, room_id)
);

create index if not exists room_visit_history_user_recent_idx
  on public.room_visit_history(user_id, last_visited_at desc);

alter table public.room_visit_history enable row level security;

drop policy if exists "Members read their own room visit history" on public.room_visit_history;
create policy "Members read their own room visit history"
  on public.room_visit_history for select to authenticated
  using (user_id = (select auth.uid()));

grant select on public.room_visit_history to authenticated;

create schema if not exists private;

create or replace function private.record_room_visit(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  if not exists (
    select 1
    from public.room_members rm
    where rm.room_id = p_room_id
      and rm.user_id = v_user_id
  ) then
    raise exception 'Room membership required';
  end if;

  insert into public.room_visit_history(user_id, room_id, last_visited_at, visit_count)
  values (v_user_id, p_room_id, now(), 1)
  on conflict (user_id, room_id) do update
    set last_visited_at = excluded.last_visited_at,
        visit_count = public.room_visit_history.visit_count + 1;
end;
$$;

revoke all on function private.record_room_visit(uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.record_room_visit(uuid) to authenticated;

create or replace function public.record_room_visit(p_room_id uuid)
returns void
language sql
security invoker
set search_path = ''
as $$
  select private.record_room_visit(p_room_id);
$$;

revoke all on function public.record_room_visit(uuid) from public, anon;
grant execute on function public.record_room_visit(uuid) to authenticated;

-- Add a persisted room category so the home dashboard chips filter real rooms.
alter table public.rooms
  add column if not exists category text not null default 'chat';

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'rooms_category_allowed'
      and conrelid = 'public.rooms'::regclass
  ) then
    alter table public.rooms
      add constraint rooms_category_allowed
      check (category in ('chat', 'music', 'games', 'social'));
  end if;
end
$$;

create index if not exists rooms_category_status_created_idx
  on public.rooms (category, status, created_at desc);

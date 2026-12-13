alter table public.room_visit_history
  add column if not exists room_name_snapshot text not null default '',
  add column if not exists room_code_snapshot text,
  add column if not exists cover_url_snapshot text,
  add column if not exists category_snapshot text,
  add column if not exists owner_id_snapshot uuid references auth.users(id) on delete set null;

create or replace function private.record_room_visit(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_room public.rooms%rowtype;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select * into v_room
  from public.rooms
  where id = p_room_id;

  if not found then
    raise exception 'Room not found';
  end if;

  if not exists (
    select 1
    from public.room_members rm
    where rm.room_id = p_room_id
      and rm.user_id = v_user_id
  ) then
    raise exception 'Room membership required';
  end if;

  insert into public.room_visit_history(
    user_id, room_id, last_visited_at, visit_count,
    room_name_snapshot, room_code_snapshot, cover_url_snapshot,
    category_snapshot, owner_id_snapshot
  )
  values (
    v_user_id, p_room_id, now(), 1,
    v_room.name, v_room.room_code, v_room.cover_url,
    v_room.category, v_room.owner_id
  )
  on conflict (user_id, room_id) do update
    set last_visited_at = excluded.last_visited_at,
        visit_count = public.room_visit_history.visit_count + 1,
        room_name_snapshot = excluded.room_name_snapshot,
        room_code_snapshot = excluded.room_code_snapshot,
        cover_url_snapshot = excluded.cover_url_snapshot,
        category_snapshot = excluded.category_snapshot,
        owner_id_snapshot = excluded.owner_id_snapshot;
end;
$$;

revoke all on function private.record_room_visit(uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.record_room_visit(uuid) to authenticated;

-- Strict room microphone-lock permissions and behavior.
-- Keep the existing set_room_mic_lock function body untouched; move app calls
-- to this additive function and remove authenticated access to the permissive RPC.
create or replace function public.set_room_mic_lock_moderator_only(
  p_room_id uuid,
  p_locked boolean
)
returns void
language plpgsql
security definer
set search_path to 'pg_catalog', 'public'
as $function$
declare
  v_owner uuid;
  v_actor text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select owner_id into v_owner
  from public.rooms
  where id = p_room_id;

  if v_owner is null then
    raise exception 'Room not found';
  end if;

  select staff_role into v_actor
  from public.room_members
  where room_id = p_room_id and user_id = auth.uid();

  if auth.uid() <> v_owner and coalesce(v_actor, 'member') <> 'moderator' then
    raise exception 'Only the room owner or moderator can lock microphones';
  end if;

  update public.rooms
  set mic_locked = p_locked, updated_at = now()
  where id = p_room_id;
  -- Deliberately do not change room_members.is_muted:
  -- room-wide mic lock is not an individual mute action.
end;
$function$;

revoke all on function public.set_room_mic_lock_moderator_only(uuid, boolean) from public, anon;
grant execute on function public.set_room_mic_lock_moderator_only(uuid, boolean) to authenticated;

-- Prevent clients from bypassing the stricter replacement via the legacy RPC.
revoke all on function public.set_room_mic_lock(uuid, boolean) from public, anon, authenticated;

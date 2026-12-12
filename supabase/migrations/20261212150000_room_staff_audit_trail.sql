create table if not exists public.room_staff_audit_logs (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  target_user_id uuid references auth.users(id) on delete set null,
  action_key text not null,
  before_data jsonb,
  after_data jsonb,
  created_at timestamptz not null default now()
);
create index if not exists room_staff_audit_room_created_idx on public.room_staff_audit_logs(room_id,created_at desc);
create index if not exists room_staff_audit_actor_created_idx on public.room_staff_audit_logs(actor_id,created_at desc);
alter table public.room_staff_audit_logs enable row level security;
revoke all on public.room_staff_audit_logs from anon,authenticated;
grant select on public.room_staff_audit_logs to authenticated;
drop policy if exists room_staff_audit_owner_read on public.room_staff_audit_logs;
create policy room_staff_audit_owner_read on public.room_staff_audit_logs for select to authenticated using (
 exists(select 1 from public.rooms r where r.id=room_id and r.owner_id=(select auth.uid()))
);
create or replace function private.capture_room_staff_audit()
returns trigger language plpgsql security definer set search_path=pg_catalog,public,private as $$
declare v_room uuid; v_target uuid; v_actor uuid:=auth.uid(); v_action text; v_before jsonb; v_after jsonb;
begin
 if tg_table_name='room_members' then
  v_room:=coalesce(new.room_id,old.room_id); v_target:=coalesce(new.user_id,old.user_id);
  if tg_op='INSERT' then v_action:='member_joined'; v_after:=jsonb_build_object('staff_role',new.staff_role,'member_role',new.member_role,'seat_number',new.seat_number,'is_muted',new.is_muted,'can_chat',new.can_chat);
  elsif tg_op='DELETE' then v_action:='member_left'; v_before:=jsonb_build_object('staff_role',old.staff_role,'member_role',old.member_role,'seat_number',old.seat_number,'is_muted',old.is_muted,'can_chat',old.can_chat);
  elsif old.staff_role is distinct from new.staff_role then v_action:='staff_role_changed'; v_before:=jsonb_build_object('staff_role',old.staff_role); v_after:=jsonb_build_object('staff_role',new.staff_role);
  elsif old.admin_muted is distinct from new.admin_muted or old.is_muted is distinct from new.is_muted then v_action:='member_mute_changed'; v_before:=jsonb_build_object('admin_muted',old.admin_muted,'is_muted',old.is_muted); v_after:=jsonb_build_object('admin_muted',new.admin_muted,'is_muted',new.is_muted);
  elsif old.seat_number is distinct from new.seat_number then v_action:='microphone_seat_changed'; v_before:=jsonb_build_object('seat_number',old.seat_number); v_after:=jsonb_build_object('seat_number',new.seat_number);
  elsif old.can_chat is distinct from new.can_chat then v_action:='chat_permission_changed'; v_before:=jsonb_build_object('can_chat',old.can_chat); v_after:=jsonb_build_object('can_chat',new.can_chat);
  else return new; end if;
 elsif tg_table_name='room_bans' then
  v_room:=coalesce(new.room_id,old.room_id); v_target:=coalesce(new.user_id,old.user_id);
  if tg_op='DELETE' then v_action:='room_ban_removed'; v_before:=jsonb_build_object('reason',old.reason,'expires_at',old.expires_at);
  else v_action:=case when tg_op='INSERT' then 'room_member_banned' else 'room_ban_updated' end; v_after:=jsonb_build_object('reason',new.reason,'expires_at',new.expires_at); end if;
  v_actor:=coalesce(v_actor,case when tg_op='DELETE' then old.created_by else new.created_by end);
 else return null; end if;
 insert into public.room_staff_audit_logs(room_id,actor_id,target_user_id,action_key,before_data,after_data) values(v_room,v_actor,v_target,v_action,v_before,v_after);
 if tg_op='DELETE' then return old; end if; return new;
end; $$;
drop trigger if exists room_members_staff_audit on public.room_members;
create trigger room_members_staff_audit after insert or update or delete on public.room_members for each row execute function private.capture_room_staff_audit();
drop trigger if exists room_bans_staff_audit on public.room_bans;
create trigger room_bans_staff_audit after insert or update or delete on public.room_bans for each row execute function private.capture_room_staff_audit();
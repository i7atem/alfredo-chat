create table if not exists public.support_assistants (
  user_id uuid primary key references auth.users(id) on delete cascade,
  granted_by uuid not null references auth.users(id),
  granted_at timestamptz not null default now(),
  is_active boolean not null default true
);
alter table public.support_assistants enable row level security;
revoke all on public.support_assistants from public, anon;
grant select on public.support_assistants to authenticated;
drop policy if exists support_assistants_read_active on public.support_assistants;
create policy support_assistants_read_active on public.support_assistants
for select to authenticated
using (is_active or user_id = auth.uid() or private.get_current_role() = 'super_admin');

alter table public.rooms add column if not exists is_support_room boolean not null default false;
create index if not exists rooms_support_room_active_idx
on public.rooms (is_support_room, status) where is_support_room = true;

create or replace function public.admin_set_support_assistant(p_user_id uuid,p_enabled boolean,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_before jsonb; v_after jsonb;
begin
 if auth.uid() is null or private.get_current_role() <> 'super_admin' then raise exception 'Only the system owner can manage Support Assistant'; end if;
 if p_user_id is null or p_user_id = auth.uid() then raise exception 'Invalid target account'; end if;
 if p_reason is null or char_length(btrim(p_reason)) < 3 or char_length(p_reason) > 500 then raise exception 'A reason is required'; end if;
 if not exists(select 1 from public.profiles where id=p_user_id) then raise exception 'Member not found'; end if;
 select jsonb_build_object('is_support_assistant',exists(select 1 from public.support_assistants where user_id=p_user_id and is_active)) into v_before;
 if p_enabled then
  insert into public.support_assistants(user_id,granted_by,granted_at,is_active) values(p_user_id,auth.uid(),now(),true)
  on conflict(user_id) do update set granted_by=excluded.granted_by,granted_at=now(),is_active=true;
 else
  update public.support_assistants set is_active=false where user_id=p_user_id;
 end if;
 v_after:=jsonb_build_object('is_support_assistant',p_enabled);
 perform private.record_admin_audit(case when p_enabled then 'support_assistant_granted' else 'support_assistant_revoked' end,'member',p_user_id::text,btrim(p_reason),v_before,v_after,jsonb_build_object('source','support_control','actor_id',auth.uid()));
end; $$;
revoke all on function public.admin_set_support_assistant(uuid,boolean,text) from public,anon;
grant execute on function public.admin_set_support_assistant(uuid,boolean,text) to authenticated;

create or replace function public.list_support_assistants()
returns table(user_id uuid,user_code text,display_name text,avatar_url text,bio text,is_private boolean)
language sql stable security definer set search_path = '' as $$
 select p.id,p.user_code::text,coalesce(p.display_name,'Member'),
        case when p.private_profile then null else p.avatar_url end,
        case when p.private_profile then '' else coalesce(p.bio,'') end,
        p.private_profile
 from public.support_assistants sa join public.profiles p on p.id=sa.user_id
 where sa.is_active order by sa.granted_at asc;
$$;
revoke all on function public.list_support_assistants() from public,anon;
grant execute on function public.list_support_assistants() to authenticated;

create or replace function public.admin_set_support_room(p_room_id uuid,p_enabled boolean,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_before jsonb; v_after jsonb;
begin
 if auth.uid() is null or private.get_current_role() <> 'super_admin' then raise exception 'Only the system owner can designate official support rooms'; end if;
 if p_room_id is null then raise exception 'Room is required'; end if;
 if p_reason is null or char_length(btrim(p_reason)) < 3 or char_length(p_reason) > 500 then raise exception 'A reason is required'; end if;
 select jsonb_build_object('is_support_room',is_support_room,'owner_id',owner_id,'status',status) into v_before
 from public.rooms where id=p_room_id for update;
 if not found then raise exception 'Room not found'; end if;
 update public.rooms set is_support_room=p_enabled,is_public=case when p_enabled then true else is_public end,updated_at=now() where id=p_room_id;
 v_after:=jsonb_build_object('is_support_room',p_enabled);
 perform private.record_admin_audit(case when p_enabled then 'support_room_designated' else 'support_room_undesignated' end,'room',p_room_id::text,btrim(p_reason),v_before,v_after,jsonb_build_object('source','support_control','actor_id',auth.uid()));
end; $$;
revoke all on function public.admin_set_support_room(uuid,boolean,text) from public,anon;
grant execute on function public.admin_set_support_room(uuid,boolean,text) to authenticated;

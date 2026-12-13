create table if not exists public.room_games (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  host_id uuid not null references auth.users(id) on delete cascade,
  game_type text not null check (game_type in ('ludo','jackaroo','uno')),
  status text not null default 'waiting' check (status in ('waiting','playing','finished')),
  max_players smallint not null default 4 check (max_players between 2 and 4),
  current_turn smallint not null default 0 check (current_turn between 0 and 3),
  state jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.room_game_players (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.room_games(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  seat_no smallint not null check (seat_no between 0 and 3),
  joined_at timestamptz not null default now(),
  unique(game_id,user_id),
  unique(game_id,seat_no)
);
create index if not exists room_games_room_status_idx on public.room_games(room_id,status,created_at desc);
create index if not exists room_game_players_game_idx on public.room_game_players(game_id,seat_no);

alter table public.room_games enable row level security;
alter table public.room_game_players enable row level security;
drop policy if exists room_games_room_members_read on public.room_games;
create policy room_games_room_members_read on public.room_games for select to authenticated
using (exists(select 1 from public.room_members rm where rm.room_id=room_games.room_id and rm.user_id=auth.uid()));
drop policy if exists room_game_players_room_members_read on public.room_game_players;
create policy room_game_players_room_members_read on public.room_game_players for select to authenticated
using (exists(select 1 from public.room_games g join public.room_members rm on rm.room_id=g.room_id where g.id=room_game_players.game_id and rm.user_id=auth.uid()));
revoke insert, update, delete on public.room_games from anon, authenticated;
revoke insert, update, delete on public.room_game_players from anon, authenticated;
grant select on public.room_games, public.room_game_players to authenticated;

create or replace function public.create_room_game(p_room_id uuid,p_game_type text,p_max_players smallint default 4)
returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_game_id uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 if p_game_type not in ('ludo','jackaroo','uno') then raise exception 'INVALID_GAME'; end if;
 if p_max_players<2 or p_max_players>4 then raise exception 'INVALID_PLAYER_COUNT'; end if;
 if not exists(select 1 from public.room_members where room_id=p_room_id and user_id=auth.uid()) then raise exception 'ROOM_MEMBERS_ONLY'; end if;
 insert into public.room_games(room_id,host_id,game_type,max_players)
 values(p_room_id,auth.uid(),p_game_type,p_max_players) returning id into v_game_id;
 insert into public.room_game_players(game_id,user_id,seat_no) values(v_game_id,auth.uid(),0);
 return v_game_id;
end $$;

create or replace function public.join_room_game(p_game_id uuid)
returns smallint language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_room uuid; v_status text; v_max smallint; v_seat smallint;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select room_id,status,max_players into v_room,v_status,v_max from public.room_games where id=p_game_id for update;
 if v_room is null then raise exception 'GAME_NOT_FOUND'; end if;
 if not exists(select 1 from public.room_members where room_id=v_room and user_id=auth.uid()) then raise exception 'ROOM_MEMBERS_ONLY'; end if;
 if exists(select 1 from public.room_game_players where game_id=p_game_id and user_id=auth.uid()) then
   select seat_no into v_seat from public.room_game_players where game_id=p_game_id and user_id=auth.uid();
   return v_seat;
 end if;
 if v_status<>'waiting' then raise exception 'GAME_ALREADY_STARTED'; end if;
 select s into v_seat from generate_series(0,3) s
 where s<v_max and not exists(select 1 from public.room_game_players p where p.game_id=p_game_id and p.seat_no=s)
 order by s limit 1;
 if v_seat is null then raise exception 'GAME_FULL'; end if;
 insert into public.room_game_players(game_id,user_id,seat_no) values(p_game_id,auth.uid(),v_seat);
 return v_seat;
end $$;

create or replace function public.leave_room_game(p_game_id uuid)
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_host uuid; v_status text;
begin
 select host_id,status into v_host,v_status from public.room_games where id=p_game_id for update;
 if v_host is null then return; end if;
 delete from public.room_game_players where game_id=p_game_id and user_id=auth.uid();
 if v_host=auth.uid() then
   if v_status='waiting' then delete from public.room_games where id=p_game_id;
   else update public.room_games set status='finished',state=state||jsonb_build_object('ended_reason','host_left'),updated_at=now() where id=p_game_id; end if;
 end if;
end $$;

create or replace function public.start_room_game(p_game_id uuid,p_initial_state jsonb)
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_host uuid; v_status text; v_count int;
begin
 select host_id,status into v_host,v_status from public.room_games where id=p_game_id for update;
 if v_host is null then raise exception 'GAME_NOT_FOUND'; end if;
 if v_host<>auth.uid() then raise exception 'HOST_ONLY'; end if;
 if v_status<>'waiting' then raise exception 'GAME_ALREADY_STARTED'; end if;
 select count(*) into v_count from public.room_game_players where game_id=p_game_id;
 if v_count<2 then raise exception 'NEED_TWO_PLAYERS'; end if;
 if jsonb_typeof(p_initial_state)<>'object' then raise exception 'INVALID_GAME_STATE'; end if;
 update public.room_games set status='playing',state=p_initial_state,current_turn=0,updated_at=now() where id=p_game_id;
end $$;

create or replace function public.submit_room_game_state(p_game_id uuid,p_state jsonb,p_next_turn smallint,p_status text default 'playing')
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_turn smallint; v_status text; v_player_count int; v_user_seat smallint;
begin
 select current_turn,status into v_turn,v_status from public.room_games where id=p_game_id for update;
 if v_status is null then raise exception 'GAME_NOT_FOUND'; end if;
 if v_status<>'playing' then raise exception 'GAME_NOT_ACTIVE'; end if;
 select seat_no into v_user_seat from public.room_game_players where game_id=p_game_id and user_id=auth.uid();
 if v_user_seat is null or v_user_seat<>v_turn then raise exception 'NOT_YOUR_TURN'; end if;
 if jsonb_typeof(p_state)<>'object' or length(p_state::text)>30000 then raise exception 'INVALID_GAME_STATE'; end if;
 if p_status not in ('playing','finished') then raise exception 'INVALID_GAME_STATUS'; end if;
 select count(*) into v_player_count from public.room_game_players where game_id=p_game_id;
 if p_next_turn<0 or p_next_turn>=v_player_count then raise exception 'INVALID_NEXT_TURN'; end if;
 update public.room_games set state=p_state,current_turn=p_next_turn,status=p_status,updated_at=now() where id=p_game_id;
end $$;

revoke all on function public.create_room_game(uuid,text,smallint) from public,anon;
revoke all on function public.join_room_game(uuid) from public,anon;
revoke all on function public.leave_room_game(uuid) from public,anon;
revoke all on function public.start_room_game(uuid,jsonb) from public,anon;
revoke all on function public.submit_room_game_state(uuid,jsonb,smallint,text) from public,anon;
grant execute on function public.create_room_game(uuid,text,smallint) to authenticated;
grant execute on function public.join_room_game(uuid) to authenticated;
grant execute on function public.leave_room_game(uuid) to authenticated;
grant execute on function public.start_room_game(uuid,jsonb) to authenticated;
grant execute on function public.submit_room_game_state(uuid,jsonb,smallint,text) to authenticated;

do $$ begin alter publication supabase_realtime add table public.room_games;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.room_game_players;
exception when duplicate_object then null; when undefined_object then null; end $$;
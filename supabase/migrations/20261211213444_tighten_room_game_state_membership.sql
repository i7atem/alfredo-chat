drop policy if exists room_games_room_members_read on public.room_games;
create policy room_games_room_members_read on public.room_games for select to authenticated
using (exists(select 1 from public.room_members rm where rm.room_id=room_games.room_id and rm.user_id=auth.uid() and coalesce(rm.room_banned,false)=false));
drop policy if exists room_game_players_room_members_read on public.room_game_players;
create policy room_game_players_room_members_read on public.room_game_players for select to authenticated
using (exists(select 1 from public.room_games g join public.room_members rm on rm.room_id=g.room_id where g.id=room_game_players.game_id and rm.user_id=auth.uid() and coalesce(rm.room_banned,false)=false));

create or replace function public.start_room_game(p_game_id uuid,p_initial_state jsonb)
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_host uuid; v_status text; v_count int; v_room uuid; v_type text; v_max smallint; v_expected text[]; v_received text[];
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select host_id,status,room_id,game_type,max_players into v_host,v_status,v_room,v_type,v_max from public.room_games where id=p_game_id for update;
 if v_host is null then raise exception 'GAME_NOT_FOUND'; end if;
 if v_host<>auth.uid() then raise exception 'HOST_ONLY'; end if;
 if not exists(select 1 from public.room_members where room_id=v_room and user_id=auth.uid() and coalesce(room_banned,false)=false) then raise exception 'ROOM_MEMBERS_ONLY'; end if;
 if v_status<>'waiting' then raise exception 'GAME_ALREADY_STARTED'; end if;
 select count(*),array_agg(gp.user_id::text order by gp.seat_no) into v_count,v_expected
 from public.room_game_players gp join public.room_members rm on rm.room_id=v_room and rm.user_id=gp.user_id
 where gp.game_id=p_game_id and coalesce(rm.room_banned,false)=false;
 if v_count<2 or v_count>v_max then raise exception 'INVALID_PLAYER_COUNT'; end if;
 if v_type='jackaroo' and v_count<>4 then raise exception 'JACKAROO_REQUIRES_FOUR_PLAYERS'; end if;
 if jsonb_typeof(p_initial_state)<>'object' or jsonb_typeof(p_initial_state->'players')<>'array' then raise exception 'INVALID_GAME_STATE'; end if;
 if jsonb_array_length(p_initial_state->'players')<>v_count then raise exception 'INVALID_GAME_STATE'; end if;
 if v_type='uno' then
   select array_agg(x order by x) into v_received from jsonb_array_elements_text(p_initial_state->'players') as x;
   if v_received is distinct from (select array_agg(x order by x) from unnest(v_expected) x) then raise exception 'GAME_PLAYERS_MISMATCH'; end if;
 else
   select array_agg(x2.user_id order by x.ord) into v_received
   from jsonb_array_elements(p_initial_state->'players') with ordinality as x(value,ord)
   cross join lateral (select x.value->>'user_id' as user_id) x2 where x2.user_id is not null;
   if v_received is distinct from v_expected then raise exception 'GAME_PLAYERS_MISMATCH'; end if;
 end if;
 update public.room_games set status='playing',state=p_initial_state,current_turn=0,updated_at=now() where id=p_game_id;
end $$;
revoke all on function public.start_room_game(uuid,jsonb) from public,anon;
grant execute on function public.start_room_game(uuid,jsonb) to authenticated;
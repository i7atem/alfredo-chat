-- Optimize room game member read policies without changing their access model.
drop policy if exists room_games_room_members_read on public.room_games;
create policy room_games_room_members_read on public.room_games
for select to authenticated
using (exists (
  select 1 from public.room_members rm
  where rm.room_id=room_games.room_id
    and rm.user_id=(select auth.uid())
    and coalesce(rm.room_banned,false)=false
));

drop policy if exists room_game_players_room_members_read on public.room_game_players;
create policy room_game_players_room_members_read on public.room_game_players
for select to authenticated
using (exists (
  select 1 from public.room_games g
  join public.room_members rm on rm.room_id=g.room_id
  where g.id=room_game_players.game_id
    and rm.user_id=(select auth.uid())
    and coalesce(rm.room_banned,false)=false
));

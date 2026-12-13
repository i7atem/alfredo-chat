create or replace function public.leave_room_game(p_game_id uuid)
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_host uuid; v_status text; v_player record;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select host_id,status into v_host,v_status from public.room_games where id=p_game_id for update;
 if v_host is null then return; end if;
 if not exists(select 1 from public.room_game_players where game_id=p_game_id and user_id=auth.uid()) then raise exception 'NOT_GAME_PLAYER'; end if;
 if v_status='playing' then
   update public.room_games set status='finished',state=state||jsonb_build_object('ended_reason','player_left','ended_by',auth.uid()::text),updated_at=now() where id=p_game_id;
   return;
 end if;
 delete from public.room_game_players where game_id=p_game_id and user_id=auth.uid();
 if v_host=auth.uid() then
   delete from public.room_games where id=p_game_id;
 elsif v_status='waiting' then
   for v_player in
     select id,seat_no,row_number() over(order by seat_no)-1 as new_seat
     from public.room_game_players where game_id=p_game_id order by seat_no
   loop
     if v_player.seat_no<>v_player.new_seat then
       update public.room_game_players set seat_no=v_player.new_seat where id=v_player.id;
     end if;
   end loop;
 end if;
end $$;
revoke all on function public.leave_room_game(uuid) from public,anon;
grant execute on function public.leave_room_game(uuid) to authenticated;

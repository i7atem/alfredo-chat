create or replace function public.leave_room_game(p_game_id uuid)
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_host uuid; v_status text;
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
 if v_host=auth.uid() then delete from public.room_games where id=p_game_id; end if;
end $$;
revoke all on function public.leave_room_game(uuid) from public,anon;
grant execute on function public.leave_room_game(uuid) to authenticated;
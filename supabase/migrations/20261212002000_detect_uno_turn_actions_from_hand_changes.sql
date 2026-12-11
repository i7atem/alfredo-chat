create or replace function public.submit_room_game_state(p_game_id uuid,p_state jsonb,p_next_turn smallint,p_status text default 'playing')
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare
 v_turn smallint; v_status text; v_room uuid; v_actor_seat smallint; v_type text;
 v_old_state jsonb; v_old_players text[]; v_new_players text[];
 v_expected_turn smallint; v_direction int; v_skip boolean:=false; v_reverse boolean:=false;
 v_card text; v_old_dice int; v_turn_index int; v_player_count int; v_next_index int;
 v_old_hand_len int; v_new_hand_len int; v_actor_id text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select current_turn,status,room_id,game_type,state into v_turn,v_status,v_room,v_type,v_old_state
 from public.room_games where id=p_game_id for update;
 if v_status is null then raise exception 'GAME_NOT_FOUND'; end if;
 if v_status<>'playing' then raise exception 'GAME_NOT_ACTIVE'; end if;
 if not exists(select 1 from public.room_members where room_id=v_room and user_id=auth.uid() and coalesce(room_banned,false)=false) then raise exception 'ROOM_MEMBERS_ONLY'; end if;
 select seat_no into v_actor_seat from public.room_game_players where game_id=p_game_id and user_id=auth.uid();
 if v_actor_seat is null or v_actor_seat<>v_turn then raise exception 'NOT_YOUR_TURN'; end if;
 if jsonb_typeof(p_state)<>'object' or length(p_state::text)>30000 then raise exception 'INVALID_GAME_STATE'; end if;
 if p_status not in ('playing','finished') then raise exception 'INVALID_GAME_STATUS'; end if;
 if jsonb_typeof(p_state->'players')<>'array' then raise exception 'INVALID_GAME_STATE'; end if;
 if v_type='uno' then
   if p_state->'players' is distinct from v_old_state->'players' then raise exception 'GAME_PLAYERS_IMMUTABLE'; end if;
 else
   select array_agg(x->>'user_id' order by ord) into v_old_players from jsonb_array_elements(v_old_state->'players') with ordinality as e(x,ord);
   select array_agg(x->>'user_id' order by ord) into v_new_players from jsonb_array_elements(p_state->'players') with ordinality as e(x,ord);
   if v_new_players is distinct from v_old_players then raise exception 'GAME_PLAYERS_IMMUTABLE'; end if;
 end if;
 if p_status='finished' and not (p_state ? 'winner' or p_state ? 'ended_reason') then raise exception 'FINISHED_GAME_REQUIRES_RESULT'; end if;
 if p_state ? 'winner' and p_state->>'winner' is not null and not exists(select 1 from public.room_game_players where game_id=p_game_id and user_id::text=p_state->>'winner') then raise exception 'INVALID_WINNER'; end if;
 if p_status='playing' then
   if v_type='ludo' then
     v_old_dice:=nullif(v_old_state->>'dice','')::int;
     if v_old_dice is null and p_state->'dice' is not null and p_state->>'dice'<>'null' then v_expected_turn:=v_turn;
     elsif v_old_dice=6 then v_expected_turn:=v_turn;
     else
       select seat_no into v_expected_turn from public.room_game_players where game_id=p_game_id and seat_no>v_turn order by seat_no limit 1;
       if v_expected_turn is null then select min(seat_no) into v_expected_turn from public.room_game_players where game_id=p_game_id; end if;
     end if;
   elsif v_type='jackaroo' then
     if (p_state->>'drawn')::boolean is true or (p_state->'card' is not null and p_state->>'card'<>'null') then v_expected_turn:=v_turn;
     else
       select seat_no into v_expected_turn from public.room_game_players where game_id=p_game_id and seat_no>v_turn order by seat_no limit 1;
       if v_expected_turn is null then select min(seat_no) into v_expected_turn from public.room_game_players where game_id=p_game_id; end if;
     end if;
   else
     v_actor_id:=auth.uid()::text;
     if jsonb_typeof(p_state->'hands')<>'object' or jsonb_typeof(v_old_state->'hands')<>'object' then raise exception 'INVALID_GAME_STATE'; end if;
     v_old_hand_len:=jsonb_array_length(coalesce(v_old_state->'hands'->v_actor_id,'[]'::jsonb));
     v_new_hand_len:=jsonb_array_length(coalesce(p_state->'hands'->v_actor_id,'[]'::jsonb));
     v_direction:=coalesce(nullif(p_state->>'direction','')::int,1);
     if v_new_hand_len<v_old_hand_len then
       v_card:=p_state->'discard'->>(jsonb_array_length(p_state->'discard')-1);
       v_skip:=right(coalesce(v_card,''),1)='S' or right(coalesce(v_card,''),2)='D2' or v_card='W4';
       v_reverse:=right(coalesce(v_card,''),1)='V';
     elsif v_new_hand_len>v_old_hand_len then
       v_skip:=false;
     else
       raise exception 'INVALID_UNO_HAND_CHANGE';
     end if;
     select rn,cnt into v_turn_index,v_player_count from (select seat_no,row_number() over(order by seat_no)-1 as rn,count(*) over() as cnt from public.room_game_players where game_id=p_game_id) seats where seat_no=v_turn;
     if v_reverse and v_player_count=2 then v_expected_turn:=v_turn;
     else
       v_next_index:=mod(v_turn_index + v_direction*(case when v_skip then 2 else 1 end) + v_player_count*4,v_player_count);
       select seat_no into v_expected_turn from (select seat_no,row_number() over(order by seat_no)-1 as rn from public.room_game_players where game_id=p_game_id) seats where rn=v_next_index;
     end if;
   end if;
   if v_expected_turn is null or p_next_turn<>v_expected_turn then raise exception 'INVALID_TURN_PROGRESSION'; end if;
 end if;
 if not exists(select 1 from public.room_game_players where game_id=p_game_id and seat_no=p_next_turn) then raise exception 'INVALID_NEXT_TURN'; end if;
 update public.room_games set state=p_state,current_turn=p_next_turn,status=p_status,updated_at=now() where id=p_game_id;
end $$;
revoke all on function public.submit_room_game_state(uuid,jsonb,smallint,text) from public,anon;
grant execute on function public.submit_room_game_state(uuid,jsonb,smallint,text) to authenticated;

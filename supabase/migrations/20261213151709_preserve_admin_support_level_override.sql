alter table public.profiles
  add column if not exists support_level_override smallint
  check (support_level_override is null or support_level_override between 1 and 32767);

create or replace function private.track_gift_support_level()
returns trigger language plpgsql security definer
set search_path = 'pg_catalog','public','private' as $$
begin
 update public.profiles
 set support_points=support_points+new.total_coins,
     support_level=case when support_level_override is null then least(100,1+((support_points+new.total_coins)/2500)::integer) else support_level_override end
 where id=new.sender_id;
 return new;
end $$;

create or replace function public.admin_set_member_support_level(p_user_id uuid,p_level integer,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_before jsonb; v_after jsonb; v_level smallint;
begin
 if auth.uid() is null or private.get_current_role()<>'super_admin' then raise exception 'Only the system owner can change support levels'; end if;
 if p_user_id is null or p_level is null or p_level<0 or p_level>32767 then raise exception 'Invalid support level'; end if;
 if p_reason is null or char_length(btrim(p_reason))<3 or char_length(p_reason)>500 then raise exception 'A reason is required'; end if;
 select jsonb_build_object('support_level',support_level,'support_level_override',support_level_override) into v_before
 from public.profiles where id=p_user_id for update;
 if not found then raise exception 'Member not found'; end if;
 update public.profiles
 set support_level_override=nullif(p_level,0),
     support_level=case when p_level=0 then least(100,1+(support_points/2500)::integer) else p_level end,
     updated_at=now()
 where id=p_user_id returning support_level into v_level;
 v_after:=jsonb_build_object('support_level',v_level,'support_level_override',nullif(p_level,0),'automatic',p_level=0);
 perform private.record_admin_audit('member_support_level_changed','member',p_user_id::text,btrim(p_reason),v_before,v_after,jsonb_build_object('source','support_control','actor_id',auth.uid()));
end $$;
revoke all on function public.admin_set_member_support_level(uuid,integer,text) from public,anon;
grant execute on function public.admin_set_member_support_level(uuid,integer,text) to authenticated;

create or replace function private.audit_admin_table_changes()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_actor uuid:=auth.uid(); v_old jsonb; v_new jsonb; v_id text; v_action text;
begin
 if v_actor is null or not private.has_any_role(array['admin','super_admin']) then
  if tg_op='DELETE' then return old; else return new; end if;
 end if;
 if tg_op in ('UPDATE','DELETE') then v_old:=to_jsonb(old); end if;
 if tg_op in ('INSERT','UPDATE') then v_new:=to_jsonb(new); end if;
 v_id:=coalesce(v_new->>'id',v_old->>'id',v_new->>'key',v_old->>'key');
 v_action:=lower(tg_table_name)||'_'||lower(tg_op);
 perform private.record_admin_audit(v_action,tg_table_name,v_id,'Admin table change',v_old,v_new,jsonb_build_object('source','database_audit_trigger','operation',tg_op));
 if tg_op='DELETE' then return old; else return new; end if;
end $$;
revoke all on function private.audit_admin_table_changes() from public,anon,authenticated;

drop trigger if exists gifts_admin_audit on public.gifts;
create trigger gifts_admin_audit after insert or update or delete on public.gifts
for each row execute function private.audit_admin_table_changes();
drop trigger if exists store_items_admin_audit on public.store_items;
create trigger store_items_admin_audit after insert or update or delete on public.store_items
for each row execute function private.audit_admin_table_changes();
drop trigger if exists coin_payment_methods_admin_audit on public.coin_payment_methods;
create trigger coin_payment_methods_admin_audit after insert or update or delete on public.coin_payment_methods
for each row execute function private.audit_admin_table_changes();
drop trigger if exists user_reports_admin_audit on public.user_reports;
create trigger user_reports_admin_audit after update on public.user_reports
for each row execute function private.audit_admin_table_changes();

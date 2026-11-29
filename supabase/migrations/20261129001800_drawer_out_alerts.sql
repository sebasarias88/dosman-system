-- =============================================================================
-- Alert the owners whenever a non-manager takes cash out of the drawer.
--
-- Until now only expenses paid from the drawer alerted. A cashier could also
-- take money out through a cash-out movement, a purchase paid from the drawer
-- or a supplier payment from the drawer, and those were logged as 'info' only.
-- Instead of rewriting each RPC, private.audit escalates those three cases to
-- 'warning' when the actor is not an owner or admin, so every path that
-- empties the drawer is covered by the same rule.
-- =============================================================================

create or replace function private.audit(
  p_action text,
  p_entity_type text,
  p_entity_id text,
  p_branch_id uuid,
  p_severity public.audit_severity default 'info',
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_severity public.audit_severity := p_severity;
begin
  if v_severity = 'info'
     and (select auth.uid()) is not null
     and not private.is_manager()
     and (
       p_action = 'cash.cash_out'
       or (p_action = 'purchase.create' and p_details ->> 'payment' = 'cash_drawer')
       or (p_action = 'supplier.payment' and coalesce((p_details ->> 'from_cash_drawer')::boolean, false))
     ) then
    v_severity := 'warning';
  end if;

  insert into public.audit_log (branch_id, actor_id, action, entity_type, entity_id, severity, details)
  values (p_branch_id, (select auth.uid()), p_action, p_entity_type, p_entity_id, v_severity, p_details);

  if v_severity <> 'info' then
    insert into public.notification_outbox (kind, branch_id, payload)
    values (
      'audit_alert',
      p_branch_id,
      jsonb_build_object('action', p_action, 'severity', v_severity, 'details', p_details,
                         'actor_id', (select auth.uid()))
    );
  end if;
end;
$$;

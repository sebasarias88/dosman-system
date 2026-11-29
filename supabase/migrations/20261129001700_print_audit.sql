-- =============================================================================
-- 17 · Prints that can open the cash drawer.
--      The drawer is opened by the printer driver on every print job, so a
--      receipt reprint or any print outside a sale is a way to open it without
--      charging. Those prints are recorded and, when suspicious, alert the owners.
-- =============================================================================

-- record_print(branch, kind, order) — called by the app right after printing.
--   reprint_receipt : receipt printed again from "Cobrados"           -> alert
--   reprint_kitchen : order ticket printed again by hand              -> alert
--   manual          : someone printed the screen (Ctrl+P, menu)       -> alert
--   bill            : pre-bill ("Cuenta") for the customer            -> activity only
--   cash_report     : cash closing summary                            -> activity only
create or replace function public.record_print(p_branch_id uuid, p_kind text, p_order_id uuid default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders;
  v_open boolean;
  v_details jsonb;
begin
  perform private.require_staff(
    array['owner', 'admin', 'cashier', 'waiter', 'kitchen']::public.app_role[], p_branch_id);

  if p_kind not in ('reprint_receipt', 'reprint_kitchen', 'manual', 'bill', 'cash_report') then
    raise exception 'Tipo de impresión no válido' using errcode = '22023';
  end if;

  if p_order_id is not null then
    select * into v_order from public.orders where id = p_order_id and branch_id = p_branch_id;
  end if;

  select exists (select 1 from public.cash_sessions where branch_id = p_branch_id and status = 'open')
    into v_open;

  v_details := jsonb_build_object('kind', p_kind, 'cash_session_open', v_open)
    || case when v_order.id is null then '{}'::jsonb
            else jsonb_build_object('order_number', v_order.order_number, 'amount', v_order.total,
                                    'order_status', v_order.status) end;

  perform private.audit(
    'print.' || p_kind, 'order', v_order.id::text, p_branch_id,
    case when p_kind in ('reprint_receipt', 'reprint_kitchen', 'manual') then 'warning' else 'info' end::public.audit_severity,
    v_details
  );
end;
$$;

revoke all on function public.record_print(uuid, text, uuid) from public, anon;
grant execute on function public.record_print(uuid, text, uuid) to authenticated;

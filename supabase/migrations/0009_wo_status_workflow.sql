-- ----------------------------------------------------------------------------
-- 0009: Replace the coarse work-order status list with the full breakdown
--   workflow the shop floor actually follows:
--     Open -> Acknowledged -> Repair started -> Repair completed
--           -> Verified -> Production restarted -> Closed
--   (On Hold / Cancelled remain as side-states, used by the existing
--   "Put On Hold" and "Cancel" buttons.)
--
-- Existing rows are re-classified from their own timestamp chain
-- (acknowledged_at, repair_started_at, ... closed_at) rather than a blind
-- label rename, so every work order lands on the status its own history
-- already implies.
-- ----------------------------------------------------------------------------

create type public.wo_status_v2 as enum (
  'open', 'acknowledged', 'repair_started', 'repair_completed',
  'verified', 'production_restarted', 'closed', 'on_hold', 'cancelled'
);

-- v_work_order_kpis selects wo.status, so it blocks dropping that column
-- until it's dropped too. Recreated unchanged at the bottom of this file.
drop view if exists public.v_work_order_kpis;

alter table public.work_orders add column status_v2 public.wo_status_v2;

update public.work_orders set status_v2 = (
  case
    when status = 'cancelled' then 'cancelled'
    when closed_at is not null then 'closed'
    when production_restart_at is not null then 'production_restarted'
    when verified_at is not null then 'verified'
    when repair_completed_at is not null then 'repair_completed'
    when repair_started_at is not null then 'repair_started'
    when acknowledged_at is not null then 'acknowledged'
    when status = 'on_hold' then 'on_hold'
    else 'open'
  end
)::public.wo_status_v2;

alter table public.work_orders alter column status_v2 set not null;
alter table public.work_orders alter column status_v2 set default 'open';

-- Status-log table is also typed on the old enum — repoint it first,
-- while the old type still exists.
alter table public.work_order_status_log
  alter column from_status type public.wo_status_v2 using (
    case from_status::text
      when 'assigned' then 'acknowledged'
      when 'in_progress' then 'repair_started'
      when 'completed' then 'repair_completed'
      else from_status::text
    end
  )::public.wo_status_v2,
  alter column to_status type public.wo_status_v2 using (
    case to_status::text
      when 'assigned' then 'acknowledged'
      when 'in_progress' then 'repair_started'
      when 'completed' then 'repair_completed'
      else to_status::text
    end
  )::public.wo_status_v2;

-- Swap the column in: drop the old one, rename the new one into place.
drop index if exists idx_wo_status;
alter table public.work_orders drop column status;
alter table public.work_orders rename column status_v2 to status;
create index idx_wo_status on public.work_orders(status);

drop type public.wo_status;
alter type public.wo_status_v2 rename to wo_status;

-- Recreate the KPI view exactly as it was (0001_init_schema.sql), now
-- reading the new status column.
create or replace view public.v_work_order_kpis as
select
  wo.id,
  wo.wo_number,
  wo.asset_id,
  a.asset_code,
  a.name as asset_name,
  wo.work_type,
  wo.origin,
  wo.status,
  wo.failure_at,
  wo.detected_at,
  wo.acknowledged_at,
  wo.arrived_at,
  wo.repair_started_at,
  wo.repair_completed_at,
  wo.production_restart_at,
  wo.closed_at,
  extract(epoch from (wo.detected_at - wo.failure_at)) / 3600.0        as detection_hours,
  extract(epoch from (wo.acknowledged_at - wo.detected_at)) / 3600.0   as acknowledge_hours,
  extract(epoch from (wo.repair_completed_at - wo.repair_started_at)) / 3600.0 as repair_hours,
  extract(epoch from (coalesce(wo.production_restart_at, wo.repair_completed_at) - wo.failure_at)) / 3600.0 as total_downtime_hours,
  wo.total_cost
from public.work_orders wo
join public.assets a on a.id = wo.asset_id;

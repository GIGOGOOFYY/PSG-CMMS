-- ----------------------------------------------------------------------------
-- 0014: EOQ / ROP inventory math.
--   EOQ (Economic Order Quantity) = sqrt(2 x annual demand x ordering cost / annual
--   holding cost per unit) — the order size that minimizes total ordering +
--   holding cost.
--   ROP (Reorder Point) = average daily usage x (lead time days + safety
--   stock days) — the stock level at which a new order should be placed so
--   it arrives before you run out.
--   Both need real usage history to mean anything, so they're computed from
--   actual 'issue' stock_transactions (consumption), not guessed.
-- ----------------------------------------------------------------------------

alter table public.spare_parts add column if not exists ordering_cost numeric default 0;        -- cost to place one purchase order (admin/shipping, not the parts themselves)
alter table public.spare_parts add column if not exists holding_cost_pct numeric default 0.2;    -- annual holding cost as a fraction of unit cost (0.2 = 20%/year is a common default)
alter table public.spare_parts add column if not exists lead_time_days numeric default 7;        -- typical time from order to delivery
alter table public.spare_parts add column if not exists safety_stock_days numeric default 3;     -- extra buffer days on top of lead time

create or replace view public.v_spare_parts_eoq as
select
  p.id as part_id,
  p.part_code,
  p.name,
  p.stock_quantity,
  p.unit_cost,
  p.ordering_cost,
  p.holding_cost_pct,
  p.lead_time_days,
  p.safety_stock_days,
  u.total_issued,
  u.days_observed,
  case when u.total_issued > 0 then u.total_issued / u.days_observed else null end as avg_daily_usage,
  case when u.total_issued > 0 then (u.total_issued / u.days_observed) * 365 else null end as annual_demand,
  case
    when u.total_issued > 0 and p.ordering_cost > 0 and p.unit_cost > 0 and p.holding_cost_pct > 0
      then sqrt(
        2 * ((u.total_issued / u.days_observed) * 365) * p.ordering_cost
        / (p.holding_cost_pct * p.unit_cost)
      )
    else null
  end as eoq,
  case
    when u.total_issued > 0
      then (u.total_issued / u.days_observed) * (coalesce(p.lead_time_days,0) + coalesce(p.safety_stock_days,0))
    else null
  end as calculated_rop
from public.spare_parts p
left join lateral (
  select
    coalesce(sum(-t.quantity), 0) as total_issued,
    greatest(30, extract(epoch from (now() - min(t.created_at))) / 86400.0) as days_observed
  from public.stock_transactions t
  where t.part_id = p.id and t.txn_type = 'issue'
) u on true;

grant select on public.v_spare_parts_eoq to authenticated;

-- ----------------------------------------------------------------------------
-- 0010: RIF-based priority backlog.
--   RIF score = Criticality weight x Priority weight x Age (days still open).
--   Criticality/Priority are each low/medium/high/critical -> weights 1/2/3/4.
--   Age is days since the work order was first detected (falls back to
--   created_at for older rows that predate detected_at being populated),
--   floored at 1 so a brand-new WO still has a score instead of zero.
--   Higher score = should be worked next. Only open (not closed/cancelled)
--   work orders get a meaningful score; closed/cancelled ones are excluded
--   from the backlog view entirely.
-- ----------------------------------------------------------------------------

create or replace function public.severity_weight(lvl text) returns int
language sql immutable as $$
  select case lvl
    when 'critical' then 4
    when 'high' then 3
    when 'medium' then 2
    when 'low' then 1
    else 1
  end
$$;

create or replace view public.v_work_order_backlog as
select
  wo.id,
  wo.wo_number,
  wo.title,
  wo.status,
  wo.priority,
  wo.work_type,
  wo.asset_id,
  a.asset_code,
  a.name as asset_name,
  a.criticality as asset_criticality,
  wo.created_at,
  wo.detected_at,
  greatest(1, extract(epoch from (now() - coalesce(wo.detected_at, wo.created_at))) / 86400.0) as age_days,
  public.severity_weight(a.criticality::text) as criticality_weight,
  public.severity_weight(wo.priority::text) as priority_weight,
  (
    public.severity_weight(a.criticality::text)
    * public.severity_weight(wo.priority::text)
    * greatest(1, extract(epoch from (now() - coalesce(wo.detected_at, wo.created_at))) / 86400.0)
  ) as rif_score
from public.work_orders wo
join public.assets a on a.id = wo.asset_id
where wo.status not in ('closed', 'cancelled');

grant select on public.v_work_order_backlog to authenticated;

-- ----------------------------------------------------------------------------
-- 0012: Dedicated Labor/Craft module.
--   A "craft" is the technician's trade (Electrical, Mechanical, Welding,
--   etc.) — distinct from `profiles.role`, which is about app permissions
--   (operator/technician/manager/admin), not trade. This lets you:
--     - tag each technician with their craft
--     - mark which craft a work order or PM plan actually needs
--     - roll up labor hours/cost per craft (Statistics page)
-- ----------------------------------------------------------------------------

create table public.crafts (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);

insert into public.crafts (name) values
  ('Electrical'), ('Mechanical'), ('Welding / Fabrication'),
  ('HVAC / Refrigeration'), ('Instrumentation'), ('Utilities'), ('General / Civil')
on conflict (name) do nothing;

alter table public.profiles add column if not exists craft_id uuid references public.crafts(id) on delete set null;
alter table public.work_orders add column if not exists required_craft_id uuid references public.crafts(id) on delete set null;
alter table public.pm_plans add column if not exists craft_id uuid references public.crafts(id) on delete set null;

create index if not exists idx_profiles_craft on public.profiles(craft_id);
create index if not exists idx_wo_craft on public.work_orders(required_craft_id);
create index if not exists idx_pm_plans_craft on public.pm_plans(craft_id);

alter table public.crafts enable row level security;
create policy "crafts_select_all" on public.crafts
  for select using (auth.role() = 'authenticated');
create policy "crafts_write_managers" on public.crafts
  for all using (public.is_manager_or_above());

grant select, insert, update, delete on public.crafts to authenticated;

-- Labor cost/hours rolled up by craft (technician's craft, not the WO's
-- required craft — this answers "how much Electrical labor did we log").
create or replace view public.v_labor_by_craft as
select
  coalesce(c.name, 'Unassigned') as craft,
  count(*) as entry_count,
  sum(l.hours) as total_hours,
  sum(l.cost) as total_cost
from public.work_order_labor l
join public.profiles p on p.id = l.technician_id
left join public.crafts c on c.id = p.craft_id
group by coalesce(c.name, 'Unassigned');

grant select on public.v_labor_by_craft to authenticated;

-- Keep the PM auto-generator (0011) carrying the plan's craft requirement
-- onto the work orders it creates.
create or replace function public.generate_due_pm_work_orders() returns integer
language plpgsql security definer as $$
declare
  plan record;
  created_count integer := 0;
  wo_now timestamptz := now();
  next_due timestamptz;
begin
  for plan in
    select * from public.pm_plans
    where is_active and next_due_at is not null and next_due_at <= wo_now
  loop
    insert into public.work_orders (
      asset_id, pm_plan_id, work_type, origin, status, priority, title,
      description, failure_at, detected_at, required_craft_id
    ) values (
      plan.asset_id, plan.id, 'preventive', 'pm_schedule', 'open', 'medium',
      'PM: ' || plan.name, plan.description, wo_now, wo_now, plan.craft_id
    );
    created_count := created_count + 1;

    next_due := null;
    if plan.trigger_type = 'calendar' and plan.interval_days is not null then
      next_due := coalesce(plan.next_due_at, wo_now) + (plan.interval_days || ' days')::interval;
    end if;

    update public.pm_plans
      set last_generated_at = wo_now, next_due_at = next_due
      where id = plan.id;
  end loop;

  return created_count;
end;
$$;

-- ----------------------------------------------------------------------------
-- 0017: Non-login technicians.
--   Some workers (e.g. workshop/contract technicians) need to be selectable
--   for labor logging and have an hourly rate on file, but never sign into
--   the app themselves — making them a full Admin · Users login is needless
--   overhead (a username, a password, a role to manage).
--   This adds a lightweight `technicians` roster, separate from `profiles`
--   (which stays for people who actually log in). work_order_labor can now
--   point at EITHER a profile (technician_id, existing) OR a technicians row
--   (contractor_id, new) — never both for the same entry, enforced below.
-- ----------------------------------------------------------------------------

create table public.technicians (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  craft_id uuid references public.crafts(id) on delete set null,
  hourly_rate numeric default 0,
  is_active boolean not null default true,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.technicians enable row level security;
create policy "technicians_select_all" on public.technicians
  for select using (auth.role() = 'authenticated');
create policy "technicians_write_managers" on public.technicians
  for all using (public.is_manager_or_above());

grant select, insert, update, delete on public.technicians to authenticated;

alter table public.work_order_labor
  add column if not exists contractor_id uuid references public.technicians(id) on delete set null;

alter table public.work_order_labor
  add constraint work_order_labor_one_worker_chk
  check (not (technician_id is not null and contractor_id is not null));

-- Rebuild the craft labor rollup to cover both logged-in technicians and
-- non-login ones.
create or replace view public.v_labor_by_craft as
select craft, count(*) as entry_count, sum(hours) as total_hours, sum(cost) as total_cost
from (
  select coalesce(c.name, 'Unassigned') as craft, l.hours, l.cost
  from public.work_order_labor l
  join public.profiles p on p.id = l.technician_id
  left join public.crafts c on c.id = p.craft_id
  where l.technician_id is not null
  union all
  select coalesce(c.name, 'Unassigned') as craft, l.hours, l.cost
  from public.work_order_labor l
  join public.technicians t on t.id = l.contractor_id
  left join public.crafts c on c.id = t.craft_id
  where l.contractor_id is not null
) combined
group by craft;

grant select on public.v_labor_by_craft to authenticated;

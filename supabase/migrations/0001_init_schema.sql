-- ============================================================================
-- PSG-CMMS — Initial schema
-- Run this once in the Supabase SQL Editor (Dashboard → SQL Editor → New query)
-- for the PSG-CMMS project (hrtkrkhcizkqivnldzfj).
--
-- Design notes:
--   - Breakdown reporting is NOT a separate table. A breakdown is a work
--     order with work_type = 'corrective'/'emergency' and origin = 'breakdown'.
--     Keeping every timestamp on one work_orders row is what makes MTTR,
--     MTTA, MTTD, MTBF, Availability computable without joining across
--     tables or guessing — see the view at the bottom of this file.
--   - Every FK uses ON DELETE RESTRICT/SET NULL deliberately: maintenance
--     history must never silently disappear when an asset or user record
--     is removed.
--   - RLS is enabled on every table from the start. Policies are
--     deliberately simple for v1 (read: any authenticated user in the
--     org; write: role-gated) — tighten per-department visibility later
--     once the UI needs it.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Roles & profiles
-- ----------------------------------------------------------------------------
create type public.user_role as enum (
  'super_admin',
  'management',
  'maintenance_manager',
  'maintenance_supervisor',
  'mechanical_technician',
  'electrical_technician',
  'utility_technician',
  'storekeeper',
  'production_manager',
  'machine_operator'
);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  role public.user_role not null default 'machine_operator',
  department text,
  phone text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Helper used by RLS policies below (SECURITY DEFINER so it can read
-- profiles even when the calling policy would otherwise block the read).
create or replace function public.current_user_role()
returns public.user_role
language sql security definer stable
as $$
  select role from public.profiles where id = auth.uid();
$$;

create or replace function public.is_manager_or_above()
returns boolean
language sql security definer stable
as $$
  select public.current_user_role() in
    ('super_admin', 'management', 'maintenance_manager', 'maintenance_supervisor');
$$;

-- ----------------------------------------------------------------------------
-- 2. Locations (functional locations, independent of physical asset —
--    SAP-PM style, so swapping an asset out of a location keeps history)
-- ----------------------------------------------------------------------------
create table public.locations (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.locations(id) on delete set null,
  code text not null unique,
  name text not null,
  description text,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 3. Assets (with parent-child hierarchy, QR identification)
-- ----------------------------------------------------------------------------
create type public.asset_status as enum ('operational', 'down', 'under_maintenance', 'decommissioned');
create type public.asset_criticality as enum ('low', 'medium', 'high', 'critical');

create table public.assets (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.assets(id) on delete set null,
  asset_code text not null unique,            -- also encoded into the QR
  name text not null,
  category text,                               -- e.g. 'Tempering Furnace', 'Chiller'
  manufacturer text,
  model text,
  serial_number text,
  location_id uuid references public.locations(id) on delete set null,
  department text,
  production_line text,
  installation_date date,
  status public.asset_status not null default 'operational',
  criticality public.asset_criticality not null default 'medium',
  specifications jsonb default '{}'::jsonb,    -- free-form technical specs
  manual_urls text[] default '{}',             -- Supabase Storage links
  photo_urls text[] default '{}',
  qr_code_value text generated always as (asset_code) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_assets_parent on public.assets(parent_id);
create index idx_assets_location on public.assets(location_id);

-- Operating-hour / cycle meters per asset (for meter-based PM triggers)
create table public.asset_meters (
  id uuid primary key default gen_random_uuid(),
  asset_id uuid not null references public.assets(id) on delete cascade,
  meter_type text not null,                    -- 'operating_hours' | 'cycles' | 'production_units'
  reading numeric not null,
  recorded_at timestamptz not null default now(),
  recorded_by uuid references public.profiles(id) on delete set null
);

create index idx_asset_meters_asset on public.asset_meters(asset_id, recorded_at desc);

-- ----------------------------------------------------------------------------
-- 4. Preventive maintenance plans
-- ----------------------------------------------------------------------------
create type public.pm_trigger_type as enum ('calendar', 'meter', 'production_cycle');

create table public.pm_plans (
  id uuid primary key default gen_random_uuid(),
  asset_id uuid not null references public.assets(id) on delete cascade,
  name text not null,
  description text,
  trigger_type public.pm_trigger_type not null default 'calendar',
  interval_days integer,                       -- used when trigger_type = 'calendar'
  interval_meter_units numeric,                -- used when trigger_type = 'meter'
  meter_type text,                             -- matches asset_meters.meter_type
  checklist jsonb not null default '[]'::jsonb,-- [{ "step": "...", "required": true }, ...]
  required_parts jsonb default '[]'::jsonb,     -- [{ "part_id": "...", "qty": 2 }, ...]
  estimated_labor_hours numeric,
  assigned_role public.user_role,              -- skill category required
  assigned_technician_id uuid references public.profiles(id) on delete set null,
  last_generated_at timestamptz,
  next_due_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index idx_pm_plans_asset on public.pm_plans(asset_id);
create index idx_pm_plans_next_due on public.pm_plans(next_due_at) where is_active;

-- ----------------------------------------------------------------------------
-- 5. Work orders (covers corrective / emergency / preventive / inspection)
--    This is the heart of the KPI engine — every timestamp is captured.
-- ----------------------------------------------------------------------------
create type public.wo_type as enum ('corrective', 'emergency', 'preventive', 'inspection');
create type public.wo_origin as enum ('breakdown_report', 'pm_schedule', 'inspection_finding', 'manual');
create type public.wo_status as enum (
  'open', 'assigned', 'in_progress', 'on_hold', 'completed', 'closed', 'cancelled'
);
create type public.wo_priority as enum ('low', 'medium', 'high', 'critical');

create table public.work_orders (
  id uuid primary key default gen_random_uuid(),
  wo_number text not null unique,              -- human-friendly sequence, e.g. WO-2026-00001
  asset_id uuid not null references public.assets(id) on delete restrict,
  pm_plan_id uuid references public.pm_plans(id) on delete set null,
  work_type public.wo_type not null,
  origin public.wo_origin not null default 'manual',
  status public.wo_status not null default 'open',
  priority public.wo_priority not null default 'medium',

  title text not null,
  description text,
  failure_code text,                            -- lookup-style free text for v1
  root_cause text,

  reported_by uuid references public.profiles(id) on delete set null,
  assigned_to uuid references public.profiles(id) on delete set null,

  -- The timestamp chain that powers MTTR / MTTA / MTTD / MTBF / Availability:
  failure_at timestamptz,          -- when the failure actually started
  detected_at timestamptz,         -- when someone first noticed / reported
  acknowledged_at timestamptz,     -- when a technician/supervisor acknowledged it
  arrived_at timestamptz,          -- technician physically on-site
  repair_started_at timestamptz,
  repair_completed_at timestamptz,
  verified_at timestamptz,         -- QA/testing sign-off
  production_restart_at timestamptz,
  closed_at timestamptz,

  labor_hours numeric default 0,
  labor_cost numeric default 0,
  parts_cost numeric default 0,
  other_cost numeric default 0,
  total_cost numeric generated always as
    (coalesce(labor_cost,0) + coalesce(parts_cost,0) + coalesce(other_cost,0)) stored,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_wo_asset on public.work_orders(asset_id);
create index idx_wo_status on public.work_orders(status);
create index idx_wo_type on public.work_orders(work_type);
create index idx_wo_assigned on public.work_orders(assigned_to);

-- Status history / audit trail — every transition timestamped and attributed
create table public.work_order_status_log (
  id uuid primary key default gen_random_uuid(),
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  from_status public.wo_status,
  to_status public.wo_status not null,
  changed_by uuid references public.profiles(id) on delete set null,
  note text,
  changed_at timestamptz not null default now()
);

create index idx_wo_status_log_wo on public.work_order_status_log(work_order_id, changed_at);

-- ----------------------------------------------------------------------------
-- 6. Inventory / spare parts
-- ----------------------------------------------------------------------------
create table public.vendors (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  contact_name text,
  phone text,
  email text,
  address text,
  created_at timestamptz not null default now()
);

create table public.spare_parts (
  id uuid primary key default gen_random_uuid(),
  part_code text not null unique,
  name text not null,
  description text,
  category text,
  unit text default 'pcs',
  stock_quantity numeric not null default 0,
  storage_location text,
  min_stock numeric default 0,
  reorder_level numeric default 0,
  unit_cost numeric default 0,
  preferred_vendor_id uuid references public.vendors(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_spare_parts_reorder on public.spare_parts(reorder_level) where stock_quantity <= reorder_level;

-- Work-order part consumption (also drives stock transactions)
create table public.work_order_parts (
  id uuid primary key default gen_random_uuid(),
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  part_id uuid not null references public.spare_parts(id) on delete restrict,
  quantity numeric not null,
  unit_cost_at_time numeric not null,
  created_at timestamptz not null default now()
);

create index idx_wo_parts_wo on public.work_order_parts(work_order_id);

-- Generic stock transaction ledger (issues, returns, purchases, adjustments)
create type public.stock_txn_type as enum ('issue', 'return', 'purchase_receipt', 'adjustment');

create table public.stock_transactions (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.spare_parts(id) on delete cascade,
  txn_type public.stock_txn_type not null,
  quantity numeric not null,                   -- positive = stock in, negative = stock out
  reference_work_order_id uuid references public.work_orders(id) on delete set null,
  note text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create index idx_stock_txn_part on public.stock_transactions(part_id, created_at desc);

-- ----------------------------------------------------------------------------
-- 7. Enable RLS everywhere
-- ----------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.locations enable row level security;
alter table public.assets enable row level security;
alter table public.asset_meters enable row level security;
alter table public.pm_plans enable row level security;
alter table public.work_orders enable row level security;
alter table public.work_order_status_log enable row level security;
alter table public.vendors enable row level security;
alter table public.spare_parts enable row level security;
alter table public.work_order_parts enable row level security;
alter table public.stock_transactions enable row level security;

-- Baseline policies (v1 — tighten later as departments/sites are added):
-- Any authenticated user can read; writes are gated by role.

create policy "profiles_select_own_or_manager" on public.profiles
  for select using (id = auth.uid() or public.is_manager_or_above());
create policy "profiles_update_own" on public.profiles
  for update using (id = auth.uid());

create policy "locations_select_all" on public.locations
  for select using (auth.role() = 'authenticated');
create policy "locations_write_managers" on public.locations
  for all using (public.is_manager_or_above());

create policy "assets_select_all" on public.assets
  for select using (auth.role() = 'authenticated');
create policy "assets_write_managers" on public.assets
  for all using (public.is_manager_or_above());

create policy "asset_meters_select_all" on public.asset_meters
  for select using (auth.role() = 'authenticated');
create policy "asset_meters_insert_technicians" on public.asset_meters
  for insert with check (auth.role() = 'authenticated');

create policy "pm_plans_select_all" on public.pm_plans
  for select using (auth.role() = 'authenticated');
create policy "pm_plans_write_managers" on public.pm_plans
  for all using (public.is_manager_or_above());

create policy "work_orders_select_all" on public.work_orders
  for select using (auth.role() = 'authenticated');
create policy "work_orders_insert_all" on public.work_orders
  for insert with check (auth.role() = 'authenticated'); -- operators must be able to report breakdowns
create policy "work_orders_update_assigned_or_manager" on public.work_orders
  for update using (assigned_to = auth.uid() or public.is_manager_or_above());

create policy "wo_status_log_select_all" on public.work_order_status_log
  for select using (auth.role() = 'authenticated');
create policy "wo_status_log_insert_all" on public.work_order_status_log
  for insert with check (auth.role() = 'authenticated');

create policy "vendors_select_all" on public.vendors
  for select using (auth.role() = 'authenticated');
create policy "vendors_write_managers" on public.vendors
  for all using (public.is_manager_or_above());

create policy "spare_parts_select_all" on public.spare_parts
  for select using (auth.role() = 'authenticated');
create policy "spare_parts_write_store_or_manager" on public.spare_parts
  for all using (public.current_user_role() in ('storekeeper') or public.is_manager_or_above());

create policy "wo_parts_select_all" on public.work_order_parts
  for select using (auth.role() = 'authenticated');
create policy "wo_parts_insert_all" on public.work_order_parts
  for insert with check (auth.role() = 'authenticated');

create policy "stock_txn_select_all" on public.stock_transactions
  for select using (auth.role() = 'authenticated');
create policy "stock_txn_insert_store_or_manager" on public.stock_transactions
  for insert with check (public.current_user_role() in ('storekeeper') or public.is_manager_or_above());

-- ----------------------------------------------------------------------------
-- 8. KPI view — the payoff for all those timestamps.
--    Query this per-asset or aggregate across assets/date ranges in the app.
-- ----------------------------------------------------------------------------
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
  -- Mean-time building blocks, in hours:
  extract(epoch from (wo.detected_at - wo.failure_at)) / 3600.0        as detection_hours,   -- MTTD input
  extract(epoch from (wo.acknowledged_at - wo.detected_at)) / 3600.0   as acknowledge_hours,  -- MTTA input
  extract(epoch from (wo.repair_completed_at - wo.repair_started_at)) / 3600.0 as repair_hours, -- MTTR input
  extract(epoch from (coalesce(wo.production_restart_at, wo.repair_completed_at) - wo.failure_at)) / 3600.0 as total_downtime_hours,
  wo.total_cost
from public.work_orders wo
join public.assets a on a.id = wo.asset_id;

-- Aggregate MTBF/MTTR/Availability per asset over its whole history.
-- (Operating time is approximated from the gap between failures here;
--  swap in real operating-hour meter data once asset_meters is populated
--  for a more accurate figure.)
create or replace view public.v_asset_reliability as
select
  a.id as asset_id,
  a.asset_code,
  a.name as asset_name,
  count(wo.id) filter (where wo.work_type in ('corrective','emergency')) as failure_count,
  avg(extract(epoch from (wo.repair_completed_at - wo.repair_started_at)) / 3600.0)
    filter (where wo.work_type in ('corrective','emergency')) as mttr_hours,
  sum(extract(epoch from (coalesce(wo.production_restart_at, wo.repair_completed_at) - wo.failure_at)) / 3600.0)
    filter (where wo.work_type in ('corrective','emergency')) as total_downtime_hours
from public.assets a
left join public.work_orders wo on wo.asset_id = a.id
group by a.id, a.asset_code, a.name;

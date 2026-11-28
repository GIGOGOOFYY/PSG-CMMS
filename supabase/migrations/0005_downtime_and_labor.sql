-- ============================================================================
-- PSG-CMMS — Asset downtime log + multi-person work order labor
-- Run this once in the Supabase SQL Editor (Dashboard → SQL Editor → New query)
-- for the PSG-CMMS project (hrtkrkhcizkqivnldzfj), after 0001-0004.
--
-- Adds two things the single work_orders timestamp chain doesn't cover:
--   - asset_downtime: explicit downtime windows against an asset (can exist
--     with or without a linked work order — a planned stoppage for cleaning
--     doesn't need one), so a per-asset "Downtimes" log/tab is possible
--     without digging through work order history.
--   - work_order_labor: one row per technician per work order, so more than
--     one person's hours/cost can be tracked on a single job instead of the
--     single combined labor_hours/labor_cost fields on work_orders.
--     work_orders.labor_hours/labor_cost stay as-is (manual override /
--     quick-entry total); the UI sums this table into them when rows exist.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Asset downtime log
-- ----------------------------------------------------------------------------
create table public.asset_downtime (
  id uuid primary key default gen_random_uuid(),
  asset_id uuid not null references public.assets(id) on delete cascade,
  work_order_id uuid references public.work_orders(id) on delete set null,
  started_at timestamptz not null,
  ended_at timestamptz,
  downtime_type text not null default 'unplanned' check (downtime_type in ('unplanned','planned')),
  reason text,
  duration_hours numeric generated always as
    (case when ended_at is null then null
          else extract(epoch from (ended_at - started_at)) / 3600.0 end) stored,
  logged_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

alter table public.asset_downtime enable row level security;

create policy asset_downtime_select_all
  on public.asset_downtime for select
  using (auth.uid() is not null);

create policy asset_downtime_insert_all
  on public.asset_downtime for insert
  with check (auth.uid() is not null);

create policy asset_downtime_write_managers
  on public.asset_downtime for update
  using (public.is_manager_or_above());

create policy asset_downtime_delete_managers
  on public.asset_downtime for delete
  using (public.is_manager_or_above());

create index idx_asset_downtime_asset on public.asset_downtime(asset_id, started_at desc);
create index idx_asset_downtime_wo on public.asset_downtime(work_order_id);

-- ----------------------------------------------------------------------------
-- 2. Multi-person work order labor
-- ----------------------------------------------------------------------------
create table public.work_order_labor (
  id uuid primary key default gen_random_uuid(),
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  technician_id uuid references public.profiles(id) on delete set null,
  hours numeric not null default 0,
  hourly_rate numeric,
  cost numeric generated always as (coalesce(hours,0) * coalesce(hourly_rate,0)) stored,
  note text,
  logged_at timestamptz not null default now(),
  created_by uuid references public.profiles(id) on delete set null
);

alter table public.work_order_labor enable row level security;

create policy work_order_labor_select_all
  on public.work_order_labor for select
  using (auth.uid() is not null);

create policy work_order_labor_insert_assigned_or_manager
  on public.work_order_labor for insert
  with check (
    public.is_manager_or_above()
    or exists (
      select 1 from public.work_orders wo
      where wo.id = work_order_id and wo.assigned_to = auth.uid()
    )
  );

create policy work_order_labor_write_managers
  on public.work_order_labor for update
  using (public.is_manager_or_above());

create policy work_order_labor_delete_managers
  on public.work_order_labor for delete
  using (public.is_manager_or_above());

create index idx_wo_labor_wo on public.work_order_labor(work_order_id);

-- ----------------------------------------------------------------------------
-- 3. Make sure PostgREST/the authenticated role can reach the new tables
--    immediately (0002's ALTER DEFAULT PRIVILEGES only covers tables created
--    by the same role afterward, which this should already satisfy — these
--    explicit grants are a belt-and-braces repeat of that migration).
-- ----------------------------------------------------------------------------
grant select, insert, update, delete on public.asset_downtime to authenticated;
grant select, insert, update, delete on public.work_order_labor to authenticated;

-- ----------------------------------------------------------------------------
-- 0013: Asset depreciation, condition monitoring, and warranty tracking.
-- ----------------------------------------------------------------------------

alter table public.assets add column if not exists purchase_date date;
alter table public.assets add column if not exists purchase_cost numeric;
alter table public.assets add column if not exists salvage_value numeric not null default 0;
alter table public.assets add column if not exists useful_life_years numeric;
alter table public.assets add column if not exists warranty_expiry date;

-- Condition monitoring: a running log, not just a single current value, so
-- degradation over time is visible (e.g. on an Asset Detail trend).
create table public.asset_condition_log (
  id uuid primary key default gen_random_uuid(),
  asset_id uuid not null references public.assets(id) on delete cascade,
  score integer not null check (score between 1 and 5),  -- 1 = failed/critical, 5 = excellent
  note text,
  logged_by uuid references public.profiles(id) on delete set null,
  logged_at timestamptz not null default now()
);

alter table public.asset_condition_log enable row level security;

create policy asset_condition_log_select_all
  on public.asset_condition_log for select
  using (auth.uid() is not null);

create policy asset_condition_log_insert_all
  on public.asset_condition_log for insert
  with check (auth.uid() is not null);

create policy asset_condition_log_write_managers
  on public.asset_condition_log for update
  using (public.is_manager_or_above());

create policy asset_condition_log_delete_managers
  on public.asset_condition_log for delete
  using (public.is_manager_or_above());

create index idx_asset_condition_log_asset on public.asset_condition_log(asset_id, logged_at desc);

grant select, insert, update, delete on public.asset_condition_log to authenticated;

-- Straight-line depreciation + warranty status, computed per asset.
create or replace view public.v_asset_financials as
select
  a.id as asset_id,
  a.asset_code,
  a.name as asset_name,
  a.purchase_date,
  a.purchase_cost,
  a.salvage_value,
  a.useful_life_years,
  a.warranty_expiry,
  greatest(0, extract(epoch from (now() - a.purchase_date::timestamptz)) / (365.25*86400)) as age_years,
  case
    when a.purchase_cost is null or a.useful_life_years is null or a.useful_life_years <= 0 or a.purchase_date is null
      then null
    else least(
      a.purchase_cost - a.salvage_value,
      (a.purchase_cost - a.salvage_value)
        * least(1.0, greatest(0, extract(epoch from (now() - a.purchase_date::timestamptz)) / (365.25*86400)) / a.useful_life_years)
    )
  end as accumulated_depreciation,
  case
    when a.purchase_cost is null or a.useful_life_years is null or a.useful_life_years <= 0 or a.purchase_date is null
      then a.purchase_cost
    else greatest(
      a.salvage_value,
      a.purchase_cost - (
        (a.purchase_cost - a.salvage_value)
        * least(1.0, greatest(0, extract(epoch from (now() - a.purchase_date::timestamptz)) / (365.25*86400)) / a.useful_life_years)
      )
    )
  end as book_value,
  case
    when a.warranty_expiry is null then null
    when a.warranty_expiry < current_date then 'expired'
    when a.warranty_expiry <= current_date + 30 then 'expiring_soon'
    else 'active'
  end as warranty_status,
  (
    select l.score from public.asset_condition_log l
    where l.asset_id = a.id order by l.logged_at desc limit 1
  ) as latest_condition_score
from public.assets a;

grant select on public.v_asset_financials to authenticated;

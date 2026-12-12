-- ----------------------------------------------------------------------------
-- 0020: Utility Logs — daily paper logbooks Moiz (utility) fills by hand,
--   moved into the CMMS: Air Compressors & Air Vessels, Water Filtration
--   Plant, and the Electrical Power Energy Meter sheet. One row per day per
--   sheet; a day with no entry just has no row (matches "-" on the paper).
--
--   KE Day/Night consumption, Solis inverter generation, and total Solar
--   generation (the monthly bar charts the utility team already tracks in
--   Excel) are computed from these daily meter readings, not re-entered —
--   see the views at the bottom.
--
--   This migration also backfills every dated entry visible on the four
--   paper-sheet photos supplied on 2026-12-12 (25/11/26 – 12/12/26). Those
--   numbers were transcribed from handwritten photos — spot-check them
--   against the paper once the Utility Logs page is live, and correct any
--   misreads there (every field is editable).
-- ----------------------------------------------------------------------------

create table public.utility_air_log (
  id uuid primary key default gen_random_uuid(),
  log_date date not null unique,

  ga30_running_hours numeric, ga30_loading_hours numeric, ga30_filter_clean boolean,
  ga30_element_temp numeric, ga30_moisture_drain boolean, ga30_oil_level boolean,

  ga75_running_hours numeric, ga75_loading_hours numeric, ga75_filter_clean boolean,
  ga75_element_temp numeric, ga75_moisture_drain boolean, ga75_oil_level boolean,

  ga15_running_hours numeric, ga15_loading_hours numeric, ga15_filter_clean boolean,
  ga15_element_temp numeric, ga15_moisture_drain boolean, ga15_oil_level boolean,

  vessel1_moisture_drain boolean, vessel2_moisture_drain boolean,
  pressure_day_start numeric, pressure_day_end numeric,

  notes text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.utility_water_log (
  id uuid primary key default gen_random_uuid(),
  log_date date not null unique,

  product_water_pressure numeric, reject_water_pressure numeric,
  product_flowrate numeric, reject_flowrate numeric,
  feed_tds numeric, product_tds numeric, reject_tds numeric, ph numeric,
  running_hours numeric,
  tank1_start_pct numeric, tank1_end_pct numeric,
  tank2_start_pct numeric, tank2_end_pct numeric,
  product_tank_start_liters numeric, product_tank_end_liters numeric,
  total_production_liters numeric,

  notes text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.utility_power_log (
  id uuid primary key default gen_random_uuid(),
  log_date date not null unique,

  pressing_830 numeric, pressing_1730 numeric,
  tempering_machine_830 numeric, tempering_machine_1730 numeric,
  tempering_blower_830 numeric, tempering_blower_1730 numeric,
  autoclave_830 numeric, autoclave_1730 numeric,
  ke_main_830 numeric, ke_main_1730 numeric,
  ga30_830 numeric, ga30_1730 numeric,
  ga30_autoclave_start numeric, ga30_autoclave_end numeric,

  -- Solis inverters log the day's generation directly (not a cumulative
  -- meter reading), read once at 5:30pm — matches the paper sheet.
  solis1_gen numeric, solis2_gen numeric, solis3_gen numeric,
  solis4_gen numeric, solis5_gen numeric,

  notes text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_utility_air_date on public.utility_air_log(log_date);
create index if not exists idx_utility_water_date on public.utility_water_log(log_date);
create index if not exists idx_utility_power_date on public.utility_power_log(log_date);

alter table public.utility_air_log enable row level security;
alter table public.utility_water_log enable row level security;
alter table public.utility_power_log enable row level security;

create policy "utility_air_select_all" on public.utility_air_log
  for select using (auth.role() = 'authenticated');
create policy "utility_air_write_utility_or_manager" on public.utility_air_log
  for all using (public.current_user_role() in ('utility_technician') or public.is_manager_or_above());

create policy "utility_water_select_all" on public.utility_water_log
  for select using (auth.role() = 'authenticated');
create policy "utility_water_write_utility_or_manager" on public.utility_water_log
  for all using (public.current_user_role() in ('utility_technician') or public.is_manager_or_above());

create policy "utility_power_select_all" on public.utility_power_log
  for select using (auth.role() = 'authenticated');
create policy "utility_power_write_utility_or_manager" on public.utility_power_log
  for all using (public.current_user_role() in ('utility_technician') or public.is_manager_or_above());

grant select, insert, update, delete on public.utility_air_log to authenticated;
grant select, insert, update, delete on public.utility_water_log to authenticated;
grant select, insert, update, delete on public.utility_power_log to authenticated;

-- KE (grid) consumption split into Day (8:30am reading -> 5:30pm reading,
-- same date) and Night (5:30pm reading -> next logged day's 8:30am
-- reading), summed per month — same logic as the existing Excel chart.
create or replace view public.v_utility_ke_monthly as
with ordered as (
  select
    log_date,
    ke_main_830,
    ke_main_1730,
    lag(ke_main_1730) over (order by log_date) as prev_1730
  from public.utility_power_log
  where ke_main_830 is not null or ke_main_1730 is not null
)
select
  date_trunc('month', log_date)::date as month,
  sum(greatest(coalesce(ke_main_1730 - ke_main_830, 0), 0)) as ke_day_kwh,
  sum(greatest(coalesce(ke_main_830 - prev_1730, 0), 0)) as ke_night_kwh
from ordered
group by 1
order by 1;

grant select on public.v_utility_ke_monthly to authenticated;

-- Solis inverter generation (and their total = "Solar Generation") per month.
create or replace view public.v_utility_solar_monthly as
select
  date_trunc('month', log_date)::date as month,
  sum(coalesce(solis1_gen,0)) as solis1_kwh,
  sum(coalesce(solis2_gen,0)) as solis2_kwh,
  sum(coalesce(solis3_gen,0)) as solis3_kwh,
  sum(coalesce(solis4_gen,0)) as solis4_kwh,
  sum(coalesce(solis5_gen,0)) as solis5_kwh,
  sum(coalesce(solis1_gen,0)+coalesce(solis2_gen,0)+coalesce(solis3_gen,0)+coalesce(solis4_gen,0)+coalesce(solis5_gen,0)) as solar_total_kwh
from public.utility_power_log
where solis1_gen is not null or solis2_gen is not null or solis3_gen is not null
   or solis4_gen is not null or solis5_gen is not null
group by 1
order by 1;

grant select on public.v_utility_solar_monthly to authenticated;

-- ----------------------------------------------------------------------------
-- Backfill — transcribed from the paper-sheet photos (25/11/26 – 12/12/26).
-- Safe to re-run: on conflict (log_date) do nothing.
-- ----------------------------------------------------------------------------

insert into public.utility_air_log (
  log_date,
  ga30_running_hours, ga30_loading_hours, ga30_filter_clean, ga30_element_temp, ga30_moisture_drain, ga30_oil_level,
  ga75_running_hours, ga75_loading_hours, ga75_filter_clean, ga75_element_temp, ga75_moisture_drain, ga75_oil_level,
  ga15_running_hours, ga15_loading_hours, ga15_filter_clean, ga15_element_temp, ga15_moisture_drain, ga15_oil_level,
  vessel1_moisture_drain, vessel2_moisture_drain, pressure_day_start, pressure_day_end
) values
  ('2026-11-26', 3843,2782,true,88,true,true,  663,541,true,42,true,true,  9189,8918,true,78,true,true,  true,true,6.1,6.5),
  ('2026-11-27', 3847,2785,true,84,true,true,  663,541,true,38,true,true,  null,null,null,null,null,null, true,true,6.2,6.5),
  ('2026-11-28', 3851,2790,true,82,true,true,  663,542,true,36,true,true,  9191,8919,true,72,true,true,  true,true,6.2,6.4),
  ('2026-11-30', 3854,2793,true,84,true,true,  663,542,true,34,true,true,  null,null,null,null,null,null, true,true,5.8,6.5),
  ('2026-12-01', 3857,2795,true,78,true,true,  663,542,true,32,true,true,  null,null,null,null,null,null, true,true,6.2,6.3),
  ('2026-12-02', 3860,2797,true,76,true,true,  663,542,true,33,true,true,  null,null,null,null,null,null, true,true,6.0,6.4),
  ('2026-12-03', 3863,2800,true,78,true,true,  663,542,true,34,true,true,  null,null,null,null,null,null, true,true,6.0,6.6),
  ('2026-12-04', 3865,2802,true,74,true,true,  664,542,true,32,true,true,  null,null,null,null,null,null, true,true,6.2,6.3),
  ('2026-12-05', 3869,2805,true,80,true,true,  665,542,true,38,true,true,  9193,8921,true,70,true,true,  true,true,6.0,6.5),
  ('2026-12-07', 3873,2809,true,76,true,true,  665,542,true,34,true,true,  null,null,null,null,null,null, true,true,5.9,6.6),
  ('2026-12-08', 3876,2812,true,78,true,true,  665,542,true,60,true,true,  9195,8923,true,82,true,true,  true,true,6.2,6.4),
  ('2026-12-09', 3880,2815,true,80,true,true,  666,542,true,32,true,true,  null,null,null,null,null,null, true,true,6.1,6.6),
  ('2026-12-10', 3884,2819,true,78,true,true,  666,542,true,34,true,true,  null,null,null,null,null,null, true,true,6.2,6.4),
  ('2026-12-12', null,null,null,null,null,null, null,null,null,null,null,null, null,null,null,null,null,null, true,true,6.0,null)
on conflict (log_date) do nothing;

insert into public.utility_water_log (
  log_date,
  product_water_pressure, reject_water_pressure, product_flowrate, reject_flowrate,
  feed_tds, product_tds, reject_tds, ph, running_hours,
  tank1_start_pct, tank1_end_pct, tank2_start_pct, tank2_end_pct,
  product_tank_start_liters, product_tank_end_liters, total_production_liters
) values
  ('2026-11-26', 180,180,15,25, 1970,136,2200, null,4.5, 100,60, 100,100, 7400,6500,4050),
  ('2026-11-27', 180,180,15,25, 2850,172,3330, null,4.5, 60,80, 100,100, 6500,7600,4050),
  ('2026-12-02', 180,180,13,25, 2770,170,3210, null,4,   100,80, 100,100, 7000,6000,3120),
  ('2026-12-07', 150,150,10,20, 2630,162,2790, null,2,   100,100, 70,90,  6000,5000,1200),
  ('2026-12-08', 150,150,10,20, 2470,222,2610, null,5,   100,80, 90,90,   5000,6000,3000),
  ('2026-12-09', 150,150,10,20, 2260,206,2320, null,5,   80,100, 90,100,  6000,7500,3000)
on conflict (log_date) do nothing;

insert into public.utility_power_log (
  log_date,
  pressing_830, pressing_1730, tempering_machine_830, tempering_machine_1730,
  tempering_blower_830, tempering_blower_1730, autoclave_830, autoclave_1730,
  ke_main_830, ke_main_1730, ga30_830, ga30_1730, ga30_autoclave_start, ga30_autoclave_end,
  solis1_gen, solis2_gen, solis3_gen, solis4_gen, solis5_gen
) values
  ('2026-11-25', 413.477,413.571, 2156.34,2157.48, 451.855,452.167, null,null, 889730.6,890990.0, 289.722,289.874, null,null, 190,280,260,300,310),
  ('2026-11-26', 413.571,414.064, 2157.69,2158.41, 452.167,452.444, null,null, 891220.2,892590.0, 289.874,290.105, null,null, 230,310,300,350,360),
  ('2026-11-27', 414.064,414.177, 2158.60,2159.59, 452.444,452.846, null,null, 892810.6,894190.0, 290.105,290.265, null,null, 170,250,245,270,285),
  ('2026-11-30', 414.177,414.177, 2159.78,2161.02, 452.846,453.250, null,null, 894505.5,895720.0, 290.265,290.485, null,null, 210,310,330,350,370),
  ('2026-12-01', 414.177,414.177, 2161.26,2162.69, 453.267,453.646, null,null, 896010.5,896910.8, 290.490,290.630, null,null, 240,320,300,360,380),
  ('2026-12-02', 414.177,414.177, 2162.91,2164.08, 453.646,454.048, null,null, 897204.4,897810.7, 290.630,290.752, null,null, 170,260,250,265,270),
  ('2026-12-03', 414.177,414.177, 2164.27,2165.46, 454.048,454.485, null,null, 898100.0,898833.0, 290.752,290.892, null,null, 110,195,200,215,220),
  ('2026-12-04', 414.177,414.177, 2165.65,2166.73, 454.485,454.851, null,null, 899030.3,899895.0, 290.892,291.045, null,null, 125,225,230,240,250),
  ('2026-12-05', 414.177,414.326, 2166.92,2167.87, 454.851,455.123, null,null, 900100.0,900880.0, 291.045,291.146, null,null, 155,150,160,170,180),
  ('2026-12-07', 414.326,414.326, 2168.05,2169.10, 455.123,455.331, null,null, 901080.2,902260.0, 291.146,291.335, null,null, 245,230,235,250,270),
  ('2026-12-08', 414.326,414.860, 2169.40,2170.70, 455.331,455.757, null,null, 902760.0,904530.0, 291.405,291.546, null,null, 285,270,265,300,320),
  ('2026-12-09', 414.860,415.052, 2170.89,2171.70, 455.757,456.000, null,null, 904762.8,905960.0, 291.546,291.715, null,null, 230,220,225,245,260),
  ('2026-12-10', 415.052,415.052, 2171.88,2173.10, 456.000,456.285, null,null, 906260.2,907370.0, 291.740,291.882, null,null, 175,170,165,180,190),
  ('2026-12-11', 415.052,415.052, 2173.31,2174.15, 456.285,456.451, null,null, 907590.6,908310.0, 291.882,292.040, null,null, 230,235,240,220,250)
on conflict (log_date) do nothing;

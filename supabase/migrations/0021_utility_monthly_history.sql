-- ----------------------------------------------------------------------------
-- 0021: Utility monthly history (before daily logging started).
--   The daily Air/Water/Power logs added in 0020 only go back to 25/11/26,
--   so v_utility_ke_monthly / v_utility_solar_monthly can't compute KE
--   Day/Night, Solis, or Solar totals for any earlier month. This adds a
--   small table of the monthly totals already tracked by hand in Excel
--   (Sep-25 through Nov-26, supplied directly by the user), and updates
--   both views to use a month's daily-computed total when one exists and
--   fall back to this manual history otherwise.
--
--   Note: for most months Solar = the sum of the 5 Solis inverters exactly,
--   but Nov-26 doesn't (Solar=39580 vs a Solis sum of 31210) — that's the
--   source data as given, stored as-is rather than "corrected" to match.
-- ----------------------------------------------------------------------------

create table public.utility_monthly_history (
  id uuid primary key default gen_random_uuid(),
  month date not null unique,  -- first of month, e.g. 2026-07-01

  ke_day_kwh numeric,
  ke_night_kwh numeric,
  solis1_kwh numeric, solis2_kwh numeric, solis3_kwh numeric,
  solis4_kwh numeric, solis5_kwh numeric,
  solar_total_kwh numeric,

  notes text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.utility_monthly_history enable row level security;

create policy "utility_monthly_history_select_all" on public.utility_monthly_history
  for select using (auth.role() = 'authenticated');
create policy "utility_monthly_history_write_utility_or_manager" on public.utility_monthly_history
  for all using (public.current_user_role() in ('utility_technician') or public.is_manager_or_above());

grant select, insert, update, delete on public.utility_monthly_history to authenticated;

insert into public.utility_monthly_history (
  month, ke_day_kwh, ke_night_kwh, solis1_kwh, solis2_kwh, solis3_kwh, solis4_kwh, solis5_kwh, solar_total_kwh
) values
  ('2025-09-01', 32538, 4788,  5946,5191,5818,5940,5883, 28778),
  ('2025-10-01', 21465,12826,  8392,7449,7705,8660,8258, 40464),
  ('2025-11-01', 16520,10317,  6519,5962,6124,6516,6320, 31441),
  ('2025-12-01', 25644,16700,  6620,5960,6345,6755,6390, 32070),
  ('2026-01-01', 39051,13847,  9325,8235,8812,9645,9020, 45037),
  ('2026-02-01', 30579,19648,  7390,6305,6875,7730,7270, 35570),
  ('2026-03-01', 16776,11568,  6850,6138,6240,7035,6905, 33168),
  ('2026-04-01', 32486, 5438, 11735,9365,10985,11670,4745, 48500),
  ('2026-05-01', 17519, 5028,  8655,8165,8260,8755,6855, 40690),
  ('2026-06-01', 10013, 2462,  5535,5580,5475,5810,5960, 28360),
  ('2026-07-01', 22868, 3656,  7325,7145,7220,7805,8065, 37560),
  ('2026-08-01', 19661, 3341,  4940,5205,5145,5505,5680, 26475),
  ('2026-09-01', 18110, 2666,  6750,7155,7085,7685,7900, 36575),
  ('2026-10-01', 23354, 5236,  7375,7680,7595,8365,8565, 39580),
  ('2026-11-01', 23466, 6164,  4925,6175,6125,6855,7130, 39580)
on conflict (month) do nothing;

-- Replace the two views so each month prefers the manual history figure
-- when one exists, and falls back to computing from the daily meter log
-- otherwise (this is how Dec-26 onward, and any later month, keeps working
-- automatically as the daily log fills in without needing new rows here).
create or replace view public.v_utility_ke_monthly as
with computed as (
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
)
select
  coalesce(h.month, c.month) as month,
  coalesce(h.ke_day_kwh, c.ke_day_kwh) as ke_day_kwh,
  coalesce(h.ke_night_kwh, c.ke_night_kwh) as ke_night_kwh
from computed c
full outer join public.utility_monthly_history h on h.month = c.month
order by 1;

grant select on public.v_utility_ke_monthly to authenticated;

create or replace view public.v_utility_solar_monthly as
with computed as (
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
)
select
  coalesce(h.month, c.month) as month,
  coalesce(h.solis1_kwh, c.solis1_kwh) as solis1_kwh,
  coalesce(h.solis2_kwh, c.solis2_kwh) as solis2_kwh,
  coalesce(h.solis3_kwh, c.solis3_kwh) as solis3_kwh,
  coalesce(h.solis4_kwh, c.solis4_kwh) as solis4_kwh,
  coalesce(h.solis5_kwh, c.solis5_kwh) as solis5_kwh,
  coalesce(h.solar_total_kwh, c.solar_total_kwh) as solar_total_kwh
from computed c
full outer join public.utility_monthly_history h on h.month = c.month
order by 1;

grant select on public.v_utility_solar_monthly to authenticated;

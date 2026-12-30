-- ----------------------------------------------------------------------------
-- KE (K-Electric) monthly billing summary
-- ----------------------------------------------------------------------------
-- Tracks, per calendar month: what K-Electric billed (units charged, amount,
-- PF penalty) alongside what PSG itself measured on its own LT meter and
-- solar generation -- so the "Units Difference" (billed vs measured) that
-- was previously tracked by hand in Excel is visible in the app and on the
-- Dashboard.
--
-- PSG's own measured units (psg_lt_units, solar_units) are normally computed
-- live from the daily utility_power_log readings (same KE Main meter and
-- Solis inverter figures already logged under Utility Logs > Power). But
-- daily meter logging in this app only started 2026-11-25, so for any month
-- not fully covered by daily logs, there's nothing to compute from --
-- psg_lt_units_override / solar_units_override exist for exactly that case:
-- set them for historical months backfilled from the old Excel sheet, leave
-- them null for any month going forward once a full month of daily readings
-- exists and the app will work it out from utility_power_log automatically.
create table public.utility_ke_bills (
  bill_month date primary key,             -- always the 1st of the month
  ke_units_charged numeric not null,        -- "KE Units Charged" on the bill
  amount numeric not null,                  -- bill amount (Rs.)
  pf_penalty numeric,                       -- power-factor penalty, if any
  psg_lt_units_override numeric,            -- only for months with no (complete) daily log to compute from
  solar_units_override numeric,             -- same, for Solis/solar generation
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.utility_ke_bills enable row level security;

create policy "ke_bills_select_all" on public.utility_ke_bills
  for select using (auth.role() = 'authenticated');
create policy "ke_bills_write_manager_or_above" on public.utility_ke_bills
  for all using (public.is_manager_or_above());

grant select, insert, update, delete on public.utility_ke_bills to authenticated;

create or replace view public.v_utility_ke_billing_monthly as
with computed as (
  select
    b.bill_month,
    b.ke_units_charged,
    b.amount,
    b.pf_penalty,
    coalesce(b.psg_lt_units_override, k.ke_day_kwh + k.ke_night_kwh, 0) as psg_lt_units,
    coalesce(b.solar_units_override, s.solar_total_kwh, 0) as solar_units
  from public.utility_ke_bills b
  left join public.v_utility_ke_monthly k on k.month = b.bill_month
  left join public.v_utility_solar_monthly s on s.month = b.bill_month
)
select
  bill_month as month,
  ke_units_charged,
  amount,
  pf_penalty,
  psg_lt_units,
  solar_units,
  psg_lt_units + solar_units as psg_total_units,
  ke_units_charged - psg_lt_units as units_difference
from computed
order by bill_month;

grant select on public.v_utility_ke_billing_monthly to authenticated;

-- ----------------------------------------------------------------------------
-- Backfill — transcribed from the user's KE billing summary spreadsheet.
-- Safe to re-run: on conflict (bill_month) do nothing.
-- ----------------------------------------------------------------------------
insert into public.utility_ke_bills
  (bill_month, ke_units_charged, amount, pf_penalty, psg_lt_units_override, solar_units_override)
values
  ('2024-01-01', 91841,  5299775, 17023, null,   null),
  ('2024-02-01', 84277,  4969823, 21993, null,   null),
  ('2024-03-01', 100230, 5807926, 5276,  null,   null),
  ('2024-04-01', 74240,  4115284, 3917,  null,   null),
  ('2024-05-01', 71406,  3885868, 638,   null,   null),
  ('2024-06-01', 59726,  3770129, 4213,  null,   null),
  ('2024-07-01', 46080,  3019259, 9189,  null,   null),
  ('2024-08-01', 63389,  4029937, 18266, null,   null),
  ('2024-09-01', 64213,  3927266, 11761, null,   null),

  ('2025-01-01', 42169,  2372215, 3894,  null,   null),
  ('2025-02-01', 56685,  3087121, 11357, null,   null),
  ('2025-03-01', 51957,  2598288, 3601,  null,   null),
  ('2025-04-01', 36315,  1809260, 13030, null,   null),
  ('2025-05-01', 32278,  1436620, 30082, null,   null),
  ('2025-06-01', 37504,  1949787, 61512, null,   null),
  ('2025-07-01', 34760,  1765133, 2893,  null,   null),
  ('2025-08-01', 43393,  2379826, 2421,  null,   null),
  ('2025-09-01', 45506,  2391428, 21586, 37326,  28778),
  ('2025-10-01', 39028,  2146882, 4839,  34291,  40464),
  ('2025-11-01', 46550,  2441519, 439,   26837,  31441),
  ('2025-12-01', 49252,  2521088, null,  42344,  32070),

  ('2026-01-01', 61938,  3234367, 4160,  52898,  45037),
  ('2026-02-01', 65214,  4867955, 957,   50227,  35570),
  ('2026-03-01', 40496,  2364727, 16988, 28344,  33168),
  ('2026-04-01', 41623,  2316203, 15799, 37924,  48500),
  ('2026-05-01', 28609,  1680686, 28422, 22547,  40690),
  ('2026-06-01', 15868,  1203863, 55520, 12475,  28360),
  ('2026-07-01', 30594,  1690458, 2139,  26524,  37560),
  ('2026-08-01', 31347,  1676762, 39627, 23002,  26475),
  ('2026-09-01', 45505,  2462182, 21613, 20776,  36575),
  ('2026-10-01', 41545,  2280603, null,  28590,  39580),
  ('2026-11-01', 46550,  2393754, 434,   29630,  39580)
on conflict (bill_month) do nothing;

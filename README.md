# PSG CMMS

Maintenance Management System for Pakistan Safety Glass — asset registry, breakdown
reporting, work orders, and reliability KPIs (MTTR / MTBF / MTTF / MTTD / MTTA / Availability).

Built the same way as PSG's other internal web apps (CRM, Production Planning, Windows
Quotation): a single `public/index.html` file — vanilla JS, no build step — talking
directly to Supabase from the browser, deployed as a Cloudflare Pages site.

**Live at: https://psg-cmms.pages.dev**

## Stack

- **Frontend:** one HTML file (`public/index.html`), Supabase JS loaded from CDN. No npm
  build, no bundler, no `node_modules` needed to run the app itself.
- **Database/Auth:** Supabase (Postgres + Row Level Security), project `hrtkrkhcizkqivnldzfj`
  (`https://hrtkrkhcizkqivnldzfj.supabase.co`) — separate from the CRM's Supabase project.
- **Hosting:** Cloudflare Pages, connected to this GitHub repo (branch `main`, build output
  directory `public`, no build command) for auto-deploy on every push. `wrangler.toml` and
  the `npm run deploy` script are left over from an earlier Cloudflare Workers deployment of
  the same code and are unused now — safe to ignore (or delete) unless you want that
  Worker (`psg-cmms.<account>.workers.dev`) back as a separate copy.

## First-time setup

1. In Supabase dashboard → Settings → API, copy the **anon / public** key for this project.
2. Open `public/index.html`, find `const SUPABASE_ANON_KEY = "__SET_ME__";` near the top of
   the `<script>` block, and paste the key in place of `__SET_ME__`.
3. Create your user with an email/password in Supabase → Authentication → Users, then add a
   matching row in the `profiles` table (see `supabase/migrations/0001_init_schema.sql`) with
   the same `id` and a `role`.

## Database

All schema changes are delivered as numbered SQL files in `supabase/migrations/`, run by hand
in the Supabase SQL Editor (no Supabase CLI/MCP automation is used against this project):

- `0001_init_schema.sql` — full schema: profiles, locations, assets, asset meters, PM plans,
  work orders (the single table that covers breakdown/corrective/emergency/preventive/
  inspection — every KPI timestamp lives on one row), spare parts, vendors, and the
  `v_work_order_kpis` / `v_asset_reliability` views that compute MTTR/MTTA/MTTD.
- `0002_grants.sql` — PostgREST table-level GRANTs (required in addition to RLS policies;
  tables created via the raw SQL Editor don't get these automatically).
- `0003_wo_number_sequence.sql` — auto-generates human-friendly work order numbers
  (`WO-2026-00001`) on insert.
- `0004_admin_and_profiles.sql` — adds an `email` column to `profiles`, a trigger that
  auto-creates a profile row whenever an admin adds a user in Supabase Dashboard →
  Authentication → Users (default role `machine_operator`), and an RLS policy letting
  managers edit any profile's role/department/active-status (not just their own).
- `0005_downtime_and_labor.sql` — adds `asset_downtime` (explicit downtime windows per
  asset, optionally linked to a work order, with a generated `duration_hours` column) and
  `work_order_labor` (one row per technician per work order, with a generated `cost` column
  from hours × hourly_rate), both with RLS and PostgREST grants.
- `0006_wo_delete_policy.sql` — adds a delete policy on `work_orders` restricted to
  `super_admin`/`management` (there was none before — RLS enabled with no policy means
  nobody could delete a work order, at any role).
- `0007_asset_photos_storage.sql` — creates a public Supabase Storage bucket
  (`asset-photos`) for nameplate/equipment photos, with policies so anyone can view a photo
  by URL but only managers and above can upload/replace/delete one.
- `0008_import_pm_tracker.sql` — one-time data import generated from PSG's existing
  `Maintenance_Tracker.xlsx` (the department's Excel PM calendar). Creates 14 facility/utility
  assets the tracker named but the CMMS didn't have yet (compressors, generators, transformer,
  L.T room, hoist cranes, AC units, UPS — edit their category/department/criticality
  afterwards if the guesses in the migration's own comment aren't quite right), then inserts
  129 PM Plans — one per (asset, task), since a tracker row covering several machines at once
  (e.g. "Cutting" covering CT-01 and CT-02) becomes a separate plan per machine. Frequency
  words map to interval_days as Daily=1, Weekly=7, Fortnightly=14, Monthly=30, Quarterly=91,
  Half Yearly=182, Yearly=365, and next_due_at is rolled forward from the tracker's original
  start date to the next occurrence on/after the import date, so nothing shows up "overdue"
  the moment it runs. Safe to re-run — both inserts skip rows that already exist.
- `0009_wo_status_workflow.sql` — replaces the old coarse work order status list
  (open/assigned/in_progress/on_hold/completed/closed/cancelled) with the real breakdown
  workflow: **Open → Acknowledged → Repair started → Repair completed → Verified →
  Production restarted → Closed** (On Hold / Cancelled still exist as side-states for the
  existing "Put On Hold"/"Cancel" buttons). Every existing work order is re-classified from
  its own timestamp chain (`acknowledged_at`, `repair_started_at`, … `closed_at`) rather than
  a blind label rename, so each one lands on the status its own history already implies.
  Rebuilds the `wo_status` enum and the `v_work_order_kpis` view that depends on it — not
  safe to re-run as-is (rerunning would fail trying to recreate a type/column that already
  exists), so only run it once.
- `0010_rif_backlog.sql` — adds `v_work_order_backlog`, a view scoring every open work order
  by RIF (asset criticality weight × WO priority weight × days still open, each
  low/medium/high/critical level worth 1-4), surfaced as the "Backlog (by priority)" tab on
  the Work Orders page. Safe to re-run (`create or replace view`/`function`).
- `0011_pm_scheduler_cron.sql` — turns "Generate Due Work Orders" into a real background job.
  Adds `generate_due_pm_work_orders()` (same logic as the old manual button: creates a work
  order for every active, calendar-based PM plan past its `next_due_at`, then rolls the due
  date forward) and schedules it via `pg_cron` to run every night at **1 AM Asia/Karachi**
  (`20:00 UTC`) — no clicking required. The PM Plans page still has a "Generate Now" button
  for forcing an extra run in between. Enables the `pg_cron` extension if it isn't already on
  for this project. Safe to re-run (the cron job is unscheduled and re-created each time).
- `0012_labor_craft_module.sql` — adds a `crafts` table (trade/skill, e.g. Electrical,
  Mechanical, Welding — distinct from the app's `role`, which is about permissions, not
  trade), seeded with 7 common trades. Adds `profiles.craft_id` (a technician's trade, set in
  Admin · Users), `work_orders.required_craft_id` and `pm_plans.craft_id` (what trade a job
  needs, set on the Work Order detail page / PM Plan form — PM-generated work orders inherit
  it automatically), and `v_labor_by_craft` (hours/cost rolled up by craft, shown on the
  Statistics page). Admin · Users also gets a small "Crafts / Trades" panel to add/remove
  crafts. Not safe to re-run as-is (creates the `crafts` table and its policies fresh) — only
  run it once.
- `0013_asset_lifecycle.sql` — adds asset depreciation, condition monitoring, and warranty
  tracking. New `assets` columns: `purchase_date`, `purchase_cost`, `salvage_value`,
  `useful_life_years`, `warranty_expiry` (all editable on the Add/Edit Asset form). New
  `asset_condition_log` table — a running 1-5 condition score + note history per asset,
  logged from the Asset Detail page (not just a single current value, so degradation over
  time is visible). New `v_asset_financials` view computes straight-line book value /
  accumulated depreciation, a warranty status (`active`/`expiring_soon` within 30 days
  /`expired`), and the latest condition score — all shown as KPI tiles on Asset Detail. Not
  safe to re-run as-is (creates `asset_condition_log` and its policies fresh) — only run it
  once.
- `0014_eoq_rop_inventory.sql` — adds EOQ (Economic Order Quantity) and ROP (Reorder Point)
  math to spare parts, computed from actual issue history rather than guessed. New
  `spare_parts` columns: `ordering_cost`, `holding_cost_pct` (annual holding cost as a % of
  unit cost, default 20%), `lead_time_days` (default 7), `safety_stock_days` (default 3) — all
  tunable per part. New `v_spare_parts_eoq` view computes average daily usage, EOQ
  (`sqrt(2 × annual demand × ordering cost / holding cost per unit)`), and a calculated ROP
  (`daily usage × (lead time + safety days)`), shown on a new "Reorder Planning" tab on the
  Inventory page with a one-click "Use as Reorder Level" button per part. A part with no
  issue history yet shows "—" instead of a misleading zero. Safe to re-run
  (`create or replace view`, guarded `add column if not exists`).
- `0015_fix_table_grants.sql` — re-applies standard Postgres grants (`all on all
  tables/sequences/routines in schema public`) to `postgres`, `anon`, `authenticated`
  and `service_role`, plus matching default privileges for future tables. Fixes a
  "permission denied for table profiles" error the `admin-create-user` Edge Function
  hit even with the correct service_role key — the usual Supabase default grants on
  the public schema had been missing. Safe to re-run any time.
- `0016_username_login.sql` — switches login from a full email address to a short
  username (e.g. "Munis"). Adds `profiles.username` (unique, case-insensitive),
  backfills one for every existing user (from their full name, falling back to their
  email), updates the 0004 auto-create-profile trigger to assign one too, and adds a
  public `username_to_email(username)` RPC the login screen calls to resolve a
  username to its backing auth email just before signing in — it returns only that
  one email string, nothing else, and only for active accounts. Not safe to re-run
  as-is (the backfill loop only touches rows with no username yet, so re-running is
  harmless, but the `alter column ... set not null` will error if anything slipped
  through — check for `null` usernames first if you ever re-run it).
- `0017_non_login_technicians.sql` — adds a lightweight `technicians` roster for
  workers who need a craft/hourly rate on file and need to be selectable for labor
  logging, but never log into the app (no username/password) — avoids the overhead
  of a full Admin · Users account for e.g. workshop/contract technicians. Adds
  `work_order_labor.contractor_id` (alongside the existing `technician_id`, which
  stays for logged-in staff — a labor entry uses exactly one of the two) and rebuilds
  `v_labor_by_craft` to roll up both. Managed from a new "Technicians (no login)"
  panel on Admin · Users. Safe to re-run (guarded `add column if not exists`,
  `create or replace view`) except the `technicians` table and its policies, which
  error if they already exist.
- `0018_assign_contractor_and_wo_ui.sql` — adds `work_orders.assigned_contractor_id` so
  a work order can be assigned to a non-login technician (0017), not just logged-in
  staff — the "Assign technician" dropdown is now grouped the same way the Labor
  section already was. A work order uses exactly one of `assigned_to` /
  `assigned_contractor_id`, enforced by a check constraint. Safe to re-run except the
  check constraint, which errors if it already exists. Paired with front-end changes:
  the "Required craft" box was removed from the work order detail page (it wasn't
  pulling its weight — crafts/PM plans still carry a required craft, it's just not a
  manually-edited field per work order anymore), and "Mark Production Restarted" now
  auto-fills `labor_hours`/`labor_cost` from the logged labor entries at that moment
  (still editable afterward if needed) — no SQL involved in that part.
- `0019_spare_parts_asset_link.sql` — adds a nullable `spare_parts.asset_id` so a part can
  optionally be tied to the specific machine it's normally used on (e.g. an air filter that
  only fits one furnace). Paired with front-end changes: an Edit button on Spare Parts (not
  just Add/Delete), a Machine column/picker in the table and the add/edit form, and a
  `machine` column in the CSV import/export (matched by asset code — an unrecognized code
  is left blank, never used to create a new asset).
- `0020_utility_logs.sql` — adds `utility_air_log`, `utility_water_log`, and
  `utility_power_log` (one row per day per sheet) for the new Utility Logs page, plus
  `v_utility_ke_monthly` / `v_utility_solar_monthly` views that compute the KE Day/Night,
  Solis, and Solar monthly totals from the daily meter readings. Also backfills every dated
  entry visible on the paper-sheet photos from 25/11/26–12/12/26 — transcribed from
  handwriting, so worth a spot-check against the paper.
- `0021_utility_monthly_history.sql` — adds `utility_monthly_history` (one row per month) for
  KE Day/Night and Solis/Solar totals from before the daily log started (Sep-25 through
  Nov-26, as supplied by the user from the existing Excel tracker), and updates
  `v_utility_ke_monthly` / `v_utility_solar_monthly` to use a month's daily-computed total
  when one exists and fall back to this table otherwise — so Dec-26 onward keeps working
  automatically as the daily log fills in, with nothing more to add here.
- `0022_manual_parts_used.sql` — drops the Inventory/Locations workflow in favor of manual part
  entry: makes `work_order_parts.part_id` nullable and adds a `part_name` text column (with a
  check that at least one of the two is set), so a part used on a work order can be typed in
  without existing in a `spare_parts` catalog row. Does not drop `spare_parts`, `vendors`,
  `locations`, or `stock_transactions` — those tables and any data in them are left untouched,
  just unused by the app now.
- `0023_requisitions.sql` — adds the Requisition Tracking, Fulfillment & Reminder system:
  `requisitions` (header, auto-numbered `RQ-2026-00001`), `requisition_items` (line items, free
  text, optionally linked to an asset and/or work order), `requisition_receipts` (an append-only
  GRN/partial-delivery log), and `requisition_status_log` (audit trail). A trigger rolls receipts
  up into each item's `qty_issued`/status and the parent requisition's status automatically. Also
  adds a small generic `app_notifications` / `app_notification_reads` pair (bell icon + critical
  pop-up on login), and a `pg_cron` job (`check_requisition_reminders()`, same mechanism as 0011's
  PM scheduler) that nightly notifies Store at day 3, Store + Maintenance Manager at day 7
  (overdue), and Store + Management at day 10 and every 5 days after (critical) for any
  requisition still open or partially fulfilled.
- `0024_drop_inventory_tables.sql` — actually drops `spare_parts`, `vendors`,
  `stock_transactions`, and `locations` (left in place by `0022`). Backfills
  `work_order_parts.part_name` from the `spare_parts` catalog first for any row that
  predates the free-text change, so older "parts used" history isn't lost, then drops
  `work_order_parts.part_id` and `assets.location_id`. `v_spare_parts_eoq` (from `0014`)
  is cascade-dropped along with `spare_parts`. This one is destructive — any data still
  in those tables (parts catalog, vendor list, stock ledger, location tree) is gone
  after running it.
- `0025_module_access.sql` — adds `module_access` (role, module_id, can_view), an
  admin-configurable table of which top-level pages each role can see in the app
  (Dashboard, Assets, Work Orders, PM Plans, Requisitions, Utility Logs, Reports,
  Statistics). Seeded so every role keeps full access except `storekeeper`, who is
  scoped to Requisitions only. Governs navigation/routing only — does not change
  row-level security. Managed from the new Admin · Access page.
- `0026_module_access_levels.sql` — upgrades `module_access.can_view` (boolean) to
  `access_level` (`'none' | 'view' | 'full'`), so seeing a page and being able to
  add/edit/delete on it are separate settings. `view` shows the page but hides every
  add/edit/delete control on it (enforced at each of those call sites in the app,
  not just at the nav level). Existing data maps straight across (`true` → `full`,
  `false` → `none`).
- `0027_fix_requisition_reminder_cron.sql` — re-enables `pg_cron` and re-schedules
  `check-requisition-reminders` (defined in `0023`). On this project the nightly
  schedule from `0023` never actually took effect even though the function itself
  worked correctly when called manually — this re-creates the schedule
  idempotently and is safe to re-run.
- `0028_ke_billing.sql` — adds `utility_ke_bills` (one row per calendar month:
  KE units charged, bill amount, PF penalty) and `v_utility_ke_billing_monthly`,
  which joins it against the existing daily Power Meter log to also surface
  PSG's own measured LT units, solar units, PSG total units, and the
  units-difference (billed − measured) that used to be tracked by hand in
  Excel. PSG's measured figures are computed live from `utility_power_log`
  once a full month of daily readings exists; `psg_lt_units_override` /
  `solar_units_override` cover any month with no (complete) daily log to
  compute from. Backfilled with the user's full KE billing history
  (Jan 2024 – Nov 2026). New "KE Billing" tab under Utility Logs (entry
  restricted to managers, not the Utility Technician), plus a Billed vs
  Measured chart on both that tab and the Dashboard.

Run them in order, once each, in the Supabase SQL Editor.

## Deploying the admin-create-user / admin-delete-user Edge Functions

Admin · Users can create and delete logins directly from the app (instead of via Supabase
Dashboard → Authentication → Users) using two Supabase Edge Functions:
`supabase/functions/admin-create-user/index.ts` and
`supabase/functions/admin-delete-user/index.ts`. These have to run server-side — creating or
deleting an auth user needs the `service_role` key, which must never be shipped to the browser
— so they're deployed separately from the static site, once each, using the Supabase CLI:

```bash
npm install -g supabase       # if you don't already have the CLI
supabase login
supabase link --project-ref hrtkrkhcizkqivnldzfj
supabase functions deploy admin-create-user --project-ref hrtkrkhcizkqivnldzfj
supabase functions deploy admin-delete-user --project-ref hrtkrkhcizkqivnldzfj
```

Or, with no CLI at all: open Edge Functions in the Supabase Dashboard, create a function named
`admin-create-user` (or `admin-delete-user`), paste in that file's contents under its Code tab,
and click Deploy.

No secrets need to be set by hand — `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are
injected automatically into every Edge Function's environment by Supabase. Both functions check
the caller is `super_admin`/`management` before doing anything, so they're safe to leave
deployed with default (JWT-required) auth. `admin-delete-user` also refuses to delete your own
account or the last remaining `super_admin`. Deleting a user removes their login entirely —
their past work orders, labor entries, etc. keep their history, with that one field cleared
(`on delete set null`), not deleted.

Until it's deployed, the "+ Add User" form in Admin · Users will show whatever error the
`fetch` to it returns — creating users in Supabase Dashboard still works exactly as before as
a fallback (they appear in Admin · Users automatically, per the 0004 trigger).

## User management

There's no self-service sign-up. To add someone:

1. Supabase Dashboard → Authentication → Users → **Add user** (email + password).
2. They now appear automatically in the app's **Admin · Users** page (visible to
   `super_admin` / `management` roles) with a default role of "machine operator".
3. From Admin · Users, set their real role and department. Role controls what they can do:
   - `super_admin` / `management` — full access, including Admin · Users.
   - `maintenance_manager` / `maintenance_supervisor` — can add/edit assets, assign work
     orders, cancel work orders.
   - Everyone else — can report breakdowns and work their own assigned work orders, but
     can't edit assets or see Admin · Users.
   - Uncheck "Active" to disable someone's access immediately without deleting their account.

Sessions auto-sign-out after 20 minutes of inactivity (mouse/keyboard/scroll/touch all reset
the timer).

## Local development

```
npm install
npm run dev     # wrangler dev — serves public/index.html locally
```

No build step: edit `public/index.html` directly and refresh the browser.

## Deploy

Push to `main` on GitHub — Cloudflare Pages auto-deploys to
https://psg-cmms.pages.dev within a minute or two. Nothing else to run.

## Domain model (see `supabase/migrations/0001_init_schema.sql` for full detail)

- **Assets** — parent/child hierarchy, criticality, status, department/production line.
- **Work Orders** — one table for every maintenance event type. A breakdown report is a
  work order with `origin = 'breakdown_report'` and `work_type` of `corrective` or
  `emergency` (set automatically from priority). The full timestamp chain
  (`failure_at` → `detected_at` → `acknowledged_at` → `arrived_at` → `repair_started_at` →
  `repair_completed_at` → `verified_at` → `production_restart_at` → `closed_at`) is what
  makes MTTR/MTTA/MTTD/MTBF/Availability computable without guessing.
- **PM Plans** — calendar, meter, or production-cycle triggered preventive maintenance.
- **Parts used** — free-text log per work order (part name, quantity, unit cost); no inventory
  catalog. The old `spare_parts` / `vendors` / `locations` / `stock_transactions` tables were
  dropped in migration `0024_drop_inventory_tables.sql`.
- **Requisitions** — the Maintenance → Store procurement workflow: a header (`requisitions`) with
  free-text line items (`requisition_items`), fulfilled via an append-only receiving ledger
  (`requisition_receipts`) that rolls up into item/requisition status automatically, with a
  nightly `pg_cron` job escalating reminders the longer one sits open.

## App features

- **Dashboard** — KPI tiles (open WOs, assets down, avg MTTR/MTTA/MTTD) plus doughnut charts
  (work orders by status, assets by status) built with Chart.js, and a recent-work-orders list.
- **Assets** — list, add, and edit (edit/add restricted to manager roles and above via both
  UI and Supabase RLS).
- **Work Orders** — list, report a breakdown, and a detail page per work order with the full
  timestamp chain as a visual timeline and one-click actions to advance it: Acknowledge →
  Arrived On-Site → Start Repair → Complete Repair → Verify → Production Restarted → Close,
  plus Hold/Resume and Cancel (managers only), technician assignment, and cost/root-cause
  entry. Every transition is written to `work_order_status_log` for an audit trail. Managers
  can also click **Edit** on any already-logged step in the timeline to correct its exact time
  (nobody logs the real moment to the second) — this updates the stored timestamp directly and
  feeds straight into the MTTR/MTTA/MTTD/MTBF calculations.
- **Admin · Users** — manager-only page to set a user's role, department, and active status,
  plus a "+ Add User" form that creates a new login directly from the app (see "Deploying the
  admin-create-user Edge Function" below) — creating users via Supabase Dashboard still works
  too, as a fallback.
- **Delete Work Order** — super_admin/management only, on the work order detail page. Unlike
  Cancel (which just sets status to `cancelled` and keeps the record), this permanently
  removes the row and its parts/labor/status-log history.
- **Nameplate / equipment photos** — upload photos of an asset from the Edit Asset form
  (managers and above); they're stored in the `asset-photos` Supabase Storage bucket (public
  read) and shown as a gallery there and on the asset's detail page. Because they're hosted in
  Supabase Storage rather than referenced from whoever's computer picked the file, every user
  sees them once the app is deployed — not just the person who uploaded them.
- **Utility Logs** — Moiz's three daily paper logbooks, moved into the app: Air Compressors
  (GA-30/GA-75(A)/GA-15) & Air Vessels, the Water Filtration Plant data log, and the Daily
  Electrical Power Energy Meter sheet. Each has its own tab under "Utility Logs" with a
  date-picker entry form (utility_technician role and managers and above can write; everyone
  can view), a historical table, and trend charts — including the KE Day/Night consumption,
  Solis inverter generation, and total Solar generation monthly bar charts, which are computed
  automatically from the daily meter readings (`v_utility_ke_monthly` / `v_utility_solar_monthly`)
  rather than entered separately. `0020_utility_logs.sql` also backfills every dated entry from
  the paper sheets covering 25/11/26–12/12/26 — those were transcribed from handwritten photos,
  so spot-check the early history against the paper and correct any misreads in the app (every
  field is editable).
- **Auto-logout** — signs out automatically after 20 minutes of no mouse/keyboard/scroll activity.
- **Asset detail page** — click any asset for its QR code (encodes the asset code — print/scan
  with any phone camera), reliability stats (failure count, avg MTTR, total downtime) from
  `v_asset_reliability`, total maintenance cost, and full work-order history for that asset.
- **PM Plans** — create recurring preventive-maintenance plans per asset (calendar / meter /
  production-cycle triggered). A "Generate Due Work Orders" button (managers) scans for plans
  whose `next_due_at` has passed, creates a `preventive` work order for each, and advances the
  plan's next due date. This is manual-trigger rather than a background cron job, since a
  static site has no server to run one — click it whenever you open the app, or make it part
  of a daily routine.
- **Parts used (manual)** — on a work order's detail page, "Parts used" is a free-text log: type
  the part name, quantity, and optional unit cost (no inventory catalog to pick from). It rolls
  the cost into the work order's `parts_cost`, same as before. There is no Inventory module
  (Spare Parts / Reorder Planning / Vendors) or Locations page — removed in favor of manual entry;
  see migration `0022_manual_parts_used.sql`.
- **Requisitions** — tracks the "Material Requisition Slip" → Store procurement workflow so a
  forgotten request can't silently age for months the way it could on paper. Supervisors/managers
  raise a requisition (auto-numbered `RQ-2026-00001`) with free-text line items — optionally tied
  to a machine and/or a work order. Storekeepers (and managers) work a dedicated "Store Queue" tab
  (oldest first), logging receipts per line with support for partial deliveries; the requisition's
  status (Open → Partially Fulfilled → Closed, or Cancelled) rolls up automatically as items are
  received, with a full status-change audit trail and an optional accountability note. A bell icon
  in the topbar and a dismissible pop-up on login surface reminders a nightly `pg_cron` job
  generates: Store is notified at day 3, Store + Maintenance Manager at day 7 (overdue), and
  Store + Management at day 10 and every 5 days after (critical) — see migration
  `0023_requisitions.sql`. The Dashboard also gets a "Requisitions Needing Attention" card.
  Storekeepers land on the "Store Queue" tab by default, which lists pending line items
  (not requisition headers) oldest-first — Date/Req #/Details/Qty/Delay/Remarks — mirroring
  the paper tracking sheet Store already kept by hand.
- **Admin · Access** — a per-role page-visibility grid (Dashboard/Assets/Work Orders/PM
  Plans/Requisitions/Utility Logs/Reports/Statistics), admin-editable with three levels
  per role per page — **No access** (hidden from the menu entirely), **View only** (page
  opens, but every add/edit/delete button on it is hidden), **Full access** (unrestricted).
  Super Admin and Management always keep Full access everywhere. This only changes what
  the app shows; it doesn't change what a role can read or write in the database (that's
  still governed by row-level security) — see migrations `0025_module_access.sql` /
  `0026_module_access_levels.sql`.
- **KE Billing** (Utility Logs tab) — one row per month for what K-Electric actually
  billed (units charged, amount, PF penalty), shown next to what PSG's own meters
  measured that month (auto-calculated from the daily Power Meter log — see
  `0028_ke_billing.sql`) with the billed-vs-measured "Units Difference" the user
  previously tracked by hand in Excel. Entry is restricted to managers. A "Billed vs
  Measured" chart appears on this tab and on the Dashboard, with the latest month's
  difference and PF penalty called out.
- **Extra KPIs on the dashboard** — Planned Maintenance % (PM work orders ÷ all work orders, by
  count), PM Completion Rate (PM work orders that reached closed/completed), and Repeat
  Breakdown Rate (share of assets with 2+ corrective/emergency work orders). These are
  reasonable approximations computed client-side, not exact labor-hour-weighted industry
  formulas — good enough to spot trends, not for audit-grade reporting.
- **CSV export** — Assets and Work Orders lists both have an Export CSV button (opens directly
  in Excel).
- **Mobile-responsive** — on narrow screens (phones/tablets) the sidebar collapses behind a ☰
  button, so technicians can use it from the shop floor.

- **Reports** — Overdue Work Orders (age thresholds by priority: 4h critical / 24h high / 72h
  medium / 7d low), Active Work Orders, Parts Shortage, and a Top-10-Assets-by-Cost chart.
- **Failure codes** — optional free-text failure code on breakdown reports and the work order
  detail page, for failure-pattern analysis later.
- **Asset links/manuals** — paste a URL (CAD file, schematic, scanned manual, photo host) onto
  an asset's detail page; stored in the asset's existing `manual_urls` column.
- **Asset downtime log** — a "Downtimes" section on each asset's detail page: log an unplanned
  or planned downtime window (start time + reason) independent of any work order, and mark it
  ended later. Duration is a generated column, so MTTR-style downtime totals don't require
  digging through work order timestamps.
- **Multi-person work order labor** — a "Labor" section on the work order detail page lets
  more than one technician log hours (+ optional hourly rate, cost auto-computed) against the
  same job, in addition to the existing single labor_hours/labor_cost quick-entry fields.
- **Statistics page** — a date-range picker plus "grouped by" doughnut charts (Assigned To,
  Priority, Category) and top-line numbers (Count, Compliant, Avg Cycle Time, Compliance Rate)
  for work orders detected in the selected window. Compliance uses the same per-priority age
  thresholds as the Reports page's overdue calculation.

## Known gaps / not yet built

This app deliberately does **not** implement every item in a full enterprise CMMS spec (the kind
of depth seen in commercial tools like eMaint/MP2 or SAP PM). Specifically left out, by choice,
because it would mean weeks of extra build for value PSG likely doesn't need yet:

- **Dedicated Labor/Craft module** — hourly wage rates, shift/vacation/sick categories, craft
  codes, overtime reports. Labor is currently just an hours+cost number per work order.
- **RIF-based priority scheduling/backlog** (Relative Importance Factor = priority × asset
  criticality) — assets already carry a `criticality` field and work orders a `priority`, so
  this could be added later as a computed sort order without a schema change.
- **Asset depreciation, condition monitoring, warranty tracking** — not built.
- **Inventory/parts catalog** — removed by choice (see `0022`/`0024`); parts used are now a
  free-text log on the work order, and procurement runs through the Requisitions workflow
  instead of EOQ/ROP math or a stock ledger.
- **Batch work order closing** — not built.
- No PDF export (CSV only).
- No barcode/camera scanning of the QR code inside the app itself — it's a printable/scannable
  code, but scanning it just needs any QR reader app pointed at the asset code; there's no
  in-app "scan to open work order" flow yet.
- PM plan generation is manual-trigger (button), not a true background scheduler.

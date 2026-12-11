# PSG CMMS — Handoff 1

**Date:** 2026-12-11
**Previous handoff:** None (this is the first handoff for this project)
**Current handoff:** `handoff1.md`
**Repo:** https://github.com/GIGOGOOFYY/PSG-CMMS (origin remote still points at the pre-rename URL `github.com/GIGOGOOFYY/psg-cmms`, which GitHub redirects — pushes succeed either way)
**Live app:** https://psg-cmms.pages.dev (Cloudflare Pages, auto-deploys on push to `main`)

---

## 1. The Goal

Build **PSG-CMMS**, a maintenance management system for Pakistan Safety Glass: asset registry,
breakdown/work-order tracking with a full timestamp chain, PM (preventive maintenance)
scheduling, spare-parts inventory, and reliability KPIs (MTTR/MTBF/MTTF/MTTD/MTTA/Availability).
Architecture mirrors PSG's other internal apps (CRM, Production Planning, Windows Quotation):
a single `public/index.html` (vanilla JS, Supabase JS from CDN, no build step), Supabase
(Postgres + Auth + RLS) as the backend, Cloudflare Pages for hosting, GitHub for source control.
No local/offline store — Supabase is the single source of truth. No secrets shipped to the
browser beyond the Supabase anon/publishable key (by design — that key is meant to be public;
the `service_role` key is never exposed to the client).

Constraints that apply to every future session on this project, carried forward from the user's
own stated rules:
- Do **not** use the Supabase MCP connector (`mcp__SupaBase__*`) against this project — it is
  bound to a *different* Supabase project (`qeyeonucnlsmbeomrrwt`, PSG's CRM/Production-Planning
  database) in this environment. All schema/data changes for PSG-CMMS are delivered as numbered
  `.sql` files under `supabase/migrations/`, run manually by the user in the Supabase SQL Editor
  against project `hrtkrkhcizkqivnldzfj`.
- Never expose the Supabase `service_role` key to the browser/client.
- Never enter passwords into third-party sites on the user's behalf.
- File delivery to the user's local machine goes to `Y:\-oldMunis\Improvements\PSG Maintenance\`
  via the device-bridge stage→commit flow, in addition to the normal git push.
- Build order preference: "one at a time" — ship one requested change, confirm it, then move to
  the next, rather than batching unrelated changes into one pass.

---

## 2. Current State

**What works (verified by the user in this session, via screenshots of the live app):**
- Login by short **username** (e.g. "Munis") instead of a full email address.
- Admin · Users: add user (creates a real login via Edge Function), **delete user** (new),
  set role/department/active status, a "Technicians (no login)" roster for workers who need a
  craft + hourly rate but no login account, with free-text (not dropdown) craft/designation entry.
- Work Order detail page: "Assign technician" and the "Labor (per technician)" picker both now
  list **Staff** (logged-in users) and **Technician** (no-login roster) as two groups in one
  dropdown — confirmed working in a live screenshot (Munis/Sufyan under Staff; Amoon/Aziz/
  Kabir/Moiz/Nadeem/Sultan under the technician group).
- The "Required craft" manual field has been removed from the Work Order detail page (crafts
  still exist on PM plans/required_craft_id, just not hand-edited per WO anymore).
- "Mark Production Restarted" auto-sums logged labor entries into `labor_hours`/`labor_cost` —
  implemented and committed; **not yet confirmed by the user in a live screenshot** that the
  sums land correctly (no evidence either way in this session beyond the code change itself).
- PM Plans page: per-row **Delete** and a **Delete All** button for the currently visible tab
  (Pending/Next 30 Days/All) — just shipped, not yet exercised by the user.
- Inventory → Spare Parts: **Export CSV**, **Import CSV** (upsert by `part_code`, auto-creates
  vendors by name), per-row **Delete**, and **Delete All** (Super Admin/Management only) — just
  shipped, not yet exercised by the user.
- Super admin (Munis) no longer appears in the "Staff" assignment/labor dropdowns; the
  no-login-technician group label reads "Technician" (was "Technicians (no login)") — just
  shipped, not yet re-screenshotted by the user.

**What's implemented but has caveats the user should know:**
- PM Plan "Trigger Type" offers Calendar / Meter / Production Cycle, but **only Calendar is
  wired up** — Meter and Production Cycle have no auto-scheduling logic behind them yet. This
  was explained to the user this session but is also worth re-confirming before anyone sets up
  a Meter/Production-Cycle plan expecting it to fire automatically.
- Deleting a spare part that has ever been consumed on a work order will fail (DB-level
  `on delete restrict` on `work_order_parts.part_id`) — the UI catches this and shows a friendly
  message suggesting the user zero out stock instead, rather than hard-deleting history.

**Not yet confirmed as run by the user:** migration `0018_assign_contractor_and_wo_ui.sql` was
delivered and the user was told to run it; the *subsequent* screenshots in this session show the
grouped "Assign technician" dropdown working live, which is strong indirect evidence the
migration was in fact run successfully (the column it adds, `assigned_contractor_id`, is what
that dropdown reads/writes) — but there is no explicit "yes I ran it" message from the user on
record. Treat as **Completed — indirectly verified**, not confirmed by direct user statement.

**Blocked / outstanding:** none currently blocked. No open bug reports from the user as of this
handoff.

---

## 3. Files Involved (this session)

| File path | Action | Purpose |
|---|---|---|
| `public/index.html` | Modified (multiple passes) | EOQ/ROP UI, delete-user, username login, non-login technicians roster + free-text craft, WO assign/labor grouping incl. technicians, Required-craft removal, labor cost auto-fill on Production Restarted, hide super_admin from staff lists, rename technician group label, PM Plans delete (single+all), Spare Parts CSV import/export + delete (single+all) |
| `supabase/migrations/0014_eoq_rop_inventory.sql` | Created | EOQ/ROP columns + `v_spare_parts_eoq` view |
| `supabase/migrations/0015_fix_table_grants.sql` | Created | Re-applies missing default Postgres grants (root cause of a 403 on user creation) |
| `supabase/migrations/0016_username_login.sql` | Created | `profiles.username`, backfill, `username_to_email()` RPC |
| `supabase/migrations/0017_non_login_technicians.sql` | Created | `technicians` table, `work_order_labor.contractor_id`, rebuilt `v_labor_by_craft` |
| `supabase/migrations/0018_assign_contractor_and_wo_ui.sql` | Created | `work_orders.assigned_contractor_id` + mutual-exclusivity check constraint |
| `supabase/functions/admin-create-user/index.ts` | Modified | Accepts/validates `username`; earlier had a temporary debug `console.log` added then removed (never committed) |
| `supabase/functions/admin-delete-user/index.ts` | Created | Deletes an Auth user; blocks self-delete and deleting the last `super_admin` |
| `README.md` | Modified (multiple passes) | Migration changelog entries 0014–0018, Edge Function deploy docs, front-end behavior notes |
| `handoff1.md` | Created (this file) | First project handoff |

No files were deleted this session. `/tmp/out/diagnose_user_permission.sql` was a one-off
diagnostic script sent to the user mid-session, not committed to the repo.

---

## 4. What Changed (this session, chronological)

1. **EOQ/ROP inventory math** — added tunable per-part `ordering_cost`, `holding_cost_pct`,
   `lead_time_days`, `safety_stock_days`; a `v_spare_parts_eoq` view computing average daily
   usage from `stock_transactions`, EOQ (`sqrt(2DS/H)`), and a calculated ROP; a new "Reorder
   Planning (EOQ/ROP)" Inventory tab with inline-editable assumptions and a one-click "Use as
   Reorder Level" button. Fixed a gating bug during the build: parts with zero usage history
   were showing a misleading `eoq = 0` instead of "—" (condition changed from
   `days_observed > 0` to `total_issued > 0`).
2. **Diagnosed and fixed "You don't have permission to create users."** — root cause was *not*
   a role/RLS problem (ruled out via a diagnostic SQL query joining `auth.users`/`profiles`),
   but a missing standard Postgres grant on the `public` schema. Found by adding a temporary
   debug line to the Edge Function, redeploying via the Supabase Dashboard "Via Editor" flow,
   and reading the Edge Function's raw JSON log output, which showed
   `"profErr":"permission denied for table profiles"`. Fixed by migration 0015 (re-applies
   `grant all ... to postgres, anon, authenticated, service_role` plus matching default
   privileges for future tables). User confirmed the SQL ran and the next user creation
   (Sufyan) succeeded.
3. **Delete User** — new `admin-delete-user` Edge Function (mirrors `admin-create-user`'s
   auth/permission pattern) plus a Delete button in Admin · Users, hidden for the
   currently-logged-in row.
4. **Username login** — replaced full-email login with a short username. `profiles.username`
   (unique, case-insensitive), a public `username_to_email()` RPC the login screen calls to
   resolve a typed username to its backing email just before `signInWithPassword`, and an
   updated Add-User form that auto-suggests a username from the full name (editable, stops
   auto-suggesting once the admin types their own).
5. **Non-login Technicians roster** — new `technicians` table for workers who need a craft +
   hourly rate tracked for labor costing but should not get a full login account. Initially
   built with a craft `<select>` restricted to the existing Crafts/Trades list; **changed per
   explicit user feedback** to a free-text input with a datalist that auto-creates a new craft
   row on the fly if the typed name doesn't already exist (`resolveCraftByName()`).
6. **Work Order Labor + Assign technician** extended to offer both Staff (profiles) and
   Technicians (the new roster) in one grouped dropdown, encoded client-side as `p:<id>` /
   `t:<id>` so the correct one of two mutually-exclusive FK columns gets written
   (`technician_id`/`contractor_id` for labor rows; `assigned_to`/`assigned_contractor_id` for
   WO assignment, each pair enforced by a Postgres check constraint).
7. **Removed the "Required craft" field** from the Work Order detail page per user request —
   crafts are still tracked on PM plans/required_craft_id, just not hand-edited per work order.
8. **Auto-fill labor cost on Production Restarted** — `advanceWo()` now special-cases the
   `production_restart_at` transition: sums all logged `work_order_labor` rows for that WO and
   writes the totals into `labor_hours`/`labor_cost` as a one-time snapshot (still manually
   editable afterward via the existing Save Costs button).
9. **Hid super_admin from Staff assignment/labor lists**, and renamed the "Technicians (no
   login)" dropdown group to just "Technician" (per explicit user request, scoped to the WO
   assign/labor dropdowns specifically — the Admin · Users panel heading was deliberately left
   as "Technicians (no login)" since that context benefits from the explanation).
10. **PM Plans: Delete (single + all)** — a Delete button per row, and a "Delete All (N)" button
    that removes every plan in the currently active tab (Pending/Next 30 Days/All; not offered
    on the Completed tab, which shows closed work orders, not PM plans). Confirmed safe: deleting
    a PM plan only sets `work_orders.pm_plan_id` to null on any historical work orders it
    generated (`on delete set null`), it does not touch or delete those work orders.
11. **Spare Parts: CSV import/export + Delete (single + all)** — Export downloads all parts as
    CSV (`part_code,name,unit,stock_quantity,reorder_level,unit_cost,vendor`). Import upserts by
    `part_code` (case-insensitive match → update; no match → insert) and auto-creates vendors by
    name if they don't already exist, using a small hand-written CSV parser (handles quoted
    fields/embedded commas). Delete is restricted to `isAdmin()` (`super_admin`/`management`)
    only, both per-row and "Delete All"; a part that has ever been consumed on a work order can't
    be hard-deleted (DB `on delete restrict`), and the UI surfaces a friendly message instead of
    a raw Postgres error.

Every change in this list was verified with a Node.js syntax check
(`node -e "...new Function(script contents)..."`) before committing — passed cleanly every time,
no JS syntax failures this session.

---

## 5. What Failed and Why

**DEAD END: RULED OUT — role/RLS mismatch as the cause of "permission denied to create users"**
- Attempted: ran a diagnostic SQL query joining `auth.users` to `public.profiles` by email to
  check `ids_match`, `profile_role`, `is_active`.
- Result: Munis's `profiles.id` matched `auth.users.id`, `role = 'super_admin'`,
  `is_active = true` — everything the Edge Function's own permission check should have accepted.
- Conclusion: the bug was not in the app's role logic or its RLS policies at all. Ruled out
  before looking at grants.
- Learning: when a Postgres error string literally says "permission denied for table X", check
  table-level GRANTs before suspecting RLS policies — RLS failures surface differently (as "no
  rows" or a policy-violation message, not a bare permission-denied).

**FAILED — NOT YET RULED OUT: none this session.** No other approach was tried and abandoned —
once the grants hypothesis was confirmed via the Edge Function log, the fix (migration 0015)
worked on the first attempt.

**Not a bug, but worth recording so it isn't re-investigated:** "A user with this email address
has already been registered" when re-creating "Aziz" was not an error to fix — Aziz had already
been successfully created on a prior attempt (visible in WO dropdowns in the same screenshot
batch). No code change was made in response to this; it was explained to the user and the
underlying real ask (non-login technicians) was addressed instead.

---

## 6. Verification and Test Results

This project has **no automated test suite, no linter, and no build step** (by design — it's a
single static HTML file). Verification in this session consisted of:

- **Verified** — JS syntax check via
  `node -e "const fs=require('fs'); const html=fs.readFileSync('public/index.html','utf8'); const m=html.match(/<script>([\s\S]*)<\/script>/); new Function(m[1]); console.log('JS syntax OK');"`
  run after every edit. Passed every time this session, no failures.
- **Verified** — `grep` sweep after removing the "Required craft" field confirmed no stray
  references to `wd_craft`, `techOptions`, or `setWoCraft` remained anywhere in `index.html`.
- **Verified by the user** (live screenshots of https://psg-cmms.pages.dev): username login
  works; Delete User works (removed from the table); non-login Technicians roster shows Amoon/
  Aziz/Kabir/Moiz/Nadeem/Sultan; the grouped Staff/Technician dropdown populates correctly on
  both "Assign technician" and the Labor section of a real work order; the username-login
  profile box in the sidebar shows "Munis / Super Admin".
- **Verified by the user, with a specific error message and a fix confirmation**: the
  "permission denied for table profiles" root cause and fix (migration 0015) — user stated
  "all SQL ran and saved on supabase" and the subsequent Sufyan user creation succeeded.
- **Not Tested / Not Verified by the user in this session:**
  - The actual numeric correctness of EOQ/ROP calculations in `v_spare_parts_eoq` against
    real PSG data (no screenshot or confirmation of the Reorder Planning tab's output).
  - The labor-cost auto-fill on "Mark Production Restarted" actually producing the correct sum
    in a live work order (code was written and syntax-checked; no screenshot confirms the
    summed values are correct in practice).
  - PM Plans Delete/Delete All, in live use.
  - Spare Parts CSV import/export and Delete/Delete All, in live use.
  - The hide-super-admin-from-Staff-list and rename-to-"Technician" change, in live use (shipped
    at the very end of this session, no follow-up screenshot yet).
  - Migration `0018` being run — see §2 "Not yet confirmed" above; treated as indirectly
    verified via later screenshots, not a direct user confirmation.

---

## 7. Next Step

**IMMEDIATE NEXT STEP:** Wait for the user to test the four features shipped at the end of this
session (PM Plans delete/delete-all, Spare Parts CSV import/export, Spare Parts delete/delete-all,
and the hidden-super-admin/renamed-"Technician" dropdown change) in the live app and report back
— either confirmation it works, or a screenshot of anything unexpected, following the established
pattern for this project (user tests in browser → sends screenshot → assistant diagnoses/fixes).

Optional follow-ups, not blocking, no action needed unless the user raises them:
- Confirm migration `0018` was actually run (low priority — behavior already looks correct).
- The README's "Known gaps / not yet built" section is now **stale** — it still lists RIF-based
  priority backlog, EOQ/ROP inventory math, asset depreciation/condition/warranty tracking, and
  a dedicated Labor/Craft module as not-yet-built, all of which have since been built (see §11
  Completed Work History). Worth a cleanup pass next time README is touched, but not urgent and
  not something to do unprompted mid-session per the user's "one at a time" preference.
- "UI not good" — the user explicitly deferred this in an earlier session with "i will tell this
  later." Do not start on UI/visual polish unless the user raises it again with specifics.
- Cloudflare: an old `psg-cmms` Cloudflare Worker (pre-dating the current Pages deployment) may
  still exist as a redundant leftover — offered to the user once before, never confirmed whether
  to delete it or keep it as a backup. Not raised again since; no action needed unless asked.

---

## 8. Project Overview

- **Name:** PSG-CMMS (Maintenance Management System), for Pakistan Safety Glass.
- **Purpose:** System of record for every machine's maintenance life — breakdown reporting,
  work order lifecycle with a full timestamp chain, PM scheduling, spare parts, and reliability
  KPIs (MTTR/MTBF/MTTF/MTTD/MTTA/Availability) — explicitly scoped to *not* match every feature
  of a full enterprise CMMS (SAP PM/Maximo-level depth) in v1.
- **Technology stack:** Single-file `public/index.html` — vanilla JS, Supabase JS v2 + Chart.js
  v4 both from CDN, no build tooling. Supabase Postgres + Auth + Row Level Security as the only
  backend. Two Supabase Edge Functions (Deno) for admin user create/delete (need the
  `service_role` key server-side). Cloudflare Pages for static hosting, auto-deploying from
  GitHub on push to `main`.
  - **Historical note:** the project *originally* started (first ~6 commits) as a
    Vite + React + TypeScript app, matching the original vision document's stated architecture.
    It was deliberately rebuilt as the current single-file vanilla-JS app (commit `eecf345`,
    "Rebuild as single-file HTML app to match PSG's other web apps") to match the pattern PSG
    already uses for its CRM, Production Planning, and Windows Quotation internal tools. This
    is an intentional, user-directed architecture decision, not an abandoned effort — do not
    propose reverting to React/TypeScript without the user asking.
- **Target users:** PSG maintenance staff (technicians, supervisors, managers) and management,
  on both desktop and mobile/shop-floor browsers.
- **Current development stage:** Actively used in production by the user (Munis, Super Admin) —
  this is not a prototype; real users (Sufyan, Aziz, Amoon, Kabir, Moiz, Nadeem, Sultan, etc.)
  and real PM plans (129, imported from the department's old Excel tracker) exist in the live
  database.
- **Deployment status:** Live at https://psg-cmms.pages.dev, auto-deploying from `main`.

---

## 9. Current System Architecture

- **Frontend:** `public/index.html` — a client-side-routed SPA-in-one-file. Global `route`
  string drives a big if/else render dispatcher; each "page" is an `async function renderX()`
  that queries Supabase directly and replaces `#content`'s `innerHTML`. No framework, no virtual
  DOM, no client-side router library — hand-rolled.
- **Backend / database:** Supabase project `hrtkrkhcizkqivnldzfj`
  (`https://hrtkrkhcizkqivnldzfj.supabase.co`), Postgres with Row Level Security on every table,
  plus explicit PostgREST GRANTs (a gap in which caused the 0015 incident — see §6/§15). Schema
  evolves via 18 numbered migration files run by hand in the Supabase SQL Editor; **no Supabase
  CLI or MCP automation is used against this project** (the MCP connector available in this
  environment is bound to a *different* Supabase project).
- **Auth:** Supabase Auth (email+password under the hood), fronted by a username-based login UI
  — the user types a short username, which is resolved to its backing email via a public
  `username_to_email()` SQL RPC before `signInWithPassword` is called. Auto-logout after 20
  minutes of inactivity.
- **Authorization / roles:** `profiles.role` drives client-side permission checks
  (`isManager()`, `isAdmin()`, `canManageInventory()`) layered on top of matching Postgres RLS
  policies (so permissions are enforced server-side too, not just hidden client-side). Roles:
  `super_admin`, `management`, `maintenance_manager`, `maintenance_supervisor`,
  `mechanical_technician`, `electrical_technician`, `utility_technician`, `storekeeper`,
  `production_manager`, `machine_operator`.
- **Edge Functions (Deno, server-side only):** `admin-create-user` and `admin-delete-user` —
  both check the caller's role is `super_admin`/`management` before touching `auth.admin.*`
  (which needs the `service_role` key, never exposed to the browser). Deployed via the Supabase
  Dashboard's "Via Editor" code-paste-and-deploy flow (the user's confirmed-working method — no
  CLI login needed).
- **Hosting / CI:** Cloudflare Pages, connected to GitHub, Framework preset "None", build output
  directory `public`, auto-deploys on push to `main`. `wrangler.toml` and the `npm run deploy`
  script are documented leftovers from an earlier, now-unused Cloudflare Workers deployment of
  the same code.
- **Key domain tables:** `profiles` (logged-in staff), `technicians` (no-login workers, craft +
  hourly rate), `crafts`, `assets` (parent/child hierarchy), `locations` (functional-location
  hierarchy, independent of assets, SAP-PM style), `pm_plans`, `work_orders` (single table
  covering every maintenance event type, with the full timestamp chain), `work_order_labor`,
  `work_order_parts`, `spare_parts`, `stock_transactions`, `vendors`, `asset_downtime`,
  `asset_condition_log`. Views: `v_work_order_kpis`, `v_asset_reliability`, `v_asset_financials`,
  `v_spare_parts_eoq`, `v_labor_by_craft`, `v_work_order_backlog` (RIF scoring).

---

## 10. Current Development Progress

| Feature / Area | Previous status | Current status | Details / evidence |
|---|---|---|---|
| Core schema (assets/WOs/PM/parts) | N/A (new) | Completed | Live, in production use |
| Work order lifecycle + timestamps | N/A | Completed | Full Open→Closed workflow, audit log |
| PM Plans (calendar trigger) | N/A | Completed | 129 real plans imported, nightly cron generates due WOs |
| PM Plans (meter / production-cycle trigger) | N/A | **Not implemented** | Selectable in UI, no scheduling logic exists |
| Inventory — basic parts/vendors | N/A | Completed | In production use |
| Inventory — EOQ/ROP math | Not built (README said so) | Completed (code) | Shipped this session; numeric correctness not user-verified |
| Inventory — CSV import/export | Did not exist | Completed (code) | Shipped this session; not yet user-verified |
| Inventory — delete (single/all) | Did not exist | Completed (code) | Shipped this session; not yet user-verified, admin-only |
| Labor/Craft module | Not built (README said so) | Completed | Shipped earlier this session (commit `d6fcafc`) |
| Non-login Technicians roster | Did not exist | Completed | User-verified via screenshot |
| Username login | Email-only | Completed | User-verified via screenshot |
| Admin delete-user | Did not exist | Completed | User-verified |
| WO assign/labor: staff + technicians grouped | Staff-only | Completed | User-verified via screenshot |
| WO assign/labor: hide super_admin, rename group label | N/A | Completed (code) | Shipped this session; not yet user-verified |
| Required-craft manual field on WO detail | Existed | Removed (by request) | User-verified (no stray refs, per grep) |
| Labor cost auto-fill on Production Restarted | Did not exist | Completed (code) | Not yet user-verified numerically |
| PM Plans delete (single/all) | Did not exist | Completed (code) | Shipped this session; not yet user-verified |
| RIF priority backlog | Not built (README said so) | Completed | Shipped earlier this session (commit `f881750`) |
| Asset depreciation/condition/warranty | Not built (README said so) | Completed | Shipped earlier this session (commit `acf235a`) |
| Table grants (403 on user creation) | Broken | Fixed | User-confirmed |

---

## 11. Completed Work History

(Consolidated from git log + this session's direct observation — see also §10's table for
status-only view. Earliest-first within each cluster.)

- **Initial build (2026-11-28):** Scaffolded as Vite+React+TypeScript, then deliberately rebuilt
  same day as the current single-file vanilla-JS app to match PSG's other internal tools.
  Delivered: initial schema, Assets, Work Orders (report breakdown + lifecycle + auto-logout +
  charts), Admin Users, Edit Asset, wo_number auto-generation. Files:
  `supabase/migrations/0001_init_schema.sql` onward, `public/index.html`.
- **2026-11-28 (continued):** PM Plans, Inventory, Locations, asset detail + QR codes, more KPIs,
  CSV export for Assets/Work Orders, Reports page, failure codes, asset links/manuals, asset
  downtime log, multi-person WO labor, Statistics page.
- **2026-11-30:** Work order delete (admin-only) + in-app user creation (the original
  `admin-create-user` Edge Function); nameplate/equipment photo uploads via Supabase Storage
  (`asset-photos` bucket, public read) with a carousel preview; email made optional on Add User;
  129 PM Plans imported from the department's `Maintenance_Tracker.xlsx`; PM Plans split into
  Pending/Next-30-Days/Completed/All tabs; Work-Orders-by-Status chart switched pie→bar; the
  coarse WO status list replaced with the full breakdown workflow (`0009_wo_status_workflow.sql`
  — re-classified every existing WO from its own timestamp chain rather than a blind label swap).
- **2026-12-09:** RIF priority backlog view + bulk close/delete for work orders; nightly
  `pg_cron` job replacing the manual "Generate Due Work Orders" button (runs 1 AM Asia/Karachi);
  dedicated Labor/Craft module (`crafts` table, `profiles.craft_id`,
  `work_orders.required_craft_id`, `v_labor_by_craft`); asset depreciation/condition/warranty
  tracking (`v_asset_financials`); EOQ/ROP inventory math; the table-grants 403 fix; delete-user;
  username login; non-login Technicians roster (initially dropdown-craft, then changed to
  free-text per user feedback); WO assign/labor extended to include non-login technicians,
  Required-craft field removed, labor cost auto-fill on Production Restarted.
- **2026-12-11 (this handoff's session, final two commits):** Hid `super_admin` from WO
  Staff lists, renamed "Technicians (no login)" group label to "Technician" in those dropdowns
  only; added PM Plans delete (single + all); added Spare Parts CSV import/export and delete
  (single + all, admin-gated). Commits `369182e`, `796a772`.

Handoff version where each item was completed: all of the above predates this handoff (this is
handoff 1, so there is no "previous handoff version" to attribute items to individually — this
section *is* that baseline record going forward).

---

## 12. Known Issues and Bugs

**None currently open.** The one bug investigated and fixed this session
("permission denied for table profiles" on user creation) is resolved — see §6 for evidence and
§5 for the root-cause trail. No other bug reports are on record as of this handoff.

**Things to watch, not bugs per se:**
- PM Plan Meter/Production-Cycle triggers are UI-selectable but functionally inert (see §10). If
  a user ever reports "my meter-based PM plan never generated a work order," this is the known,
  expected (if unhelpfully silent) cause — not a new bug to debug from scratch.
- Deleting a spare part with prior usage history will always fail at the DB level
  (`on delete restrict` on `work_order_parts.part_id`) — this is intentional data protection,
  not a bug, and the UI already surfaces a friendly message for it (see §4 item 11).

---

## 13. Pending Tasks

### Critical
None.

### High Priority
- **User verification of this session's last four shipped features** (PM Plans delete/delete-all,
  Spare Parts CSV import/export, Spare Parts delete/delete-all, hide-super-admin/rename-label) —
  no code work pending, just waiting on the user's next message per the established
  test→screenshot→fix loop.

### Normal Priority
- README "Known gaps / not yet built" section is stale — lists several features (RIF backlog,
  EOQ/ROP, asset depreciation/condition/warranty, Labor/Craft module) that have since been built.
  Low urgency; do opportunistically next time README is touched for an unrelated reason, not as
  a standalone task unless asked.
- Confirm (next time it's convenient, not urgent) that migration `0018` was actually run against
  the live database — current evidence is indirect (the UI behavior it enables appears to work).
- "UI not good" — explicitly deferred by the user in an earlier session ("i will tell this
  later"). **Do not start this unprompted.** Only act once the user raises it again with
  specifics about what to change.
- Old Cloudflare Worker (`psg-cmms.<account>.workers.dev`, pre-dating the Pages deployment) may
  still exist as a redundant leftover. Offered to delete once, never confirmed either way by the
  user. Not urgent, no action needed unless the user brings it up.

---

## 14. Important Technical and Business Decisions

- **Single-file vanilla-JS over React/TypeScript** — the project literally started as
  Vite+React+TS (matching the original vision doc) and was deliberately rebuilt same-day to a
  single `index.html` to match the architecture of PSG's other internal tools (CRM, Production
  Planning, Windows Quotation). This is a confirmed, intentional decision — don't propose
  reverting without the user asking.
- **No Supabase MCP/CLI automation against this project** — all schema changes go through
  numbered `.sql` files the user runs by hand in the Supabase SQL Editor. This project's
  Supabase instance (`hrtkrkhcizkqivnldzfj`) is distinct from the one the environment's
  `mcp__SupaBase__*` connector is bound to (`qeyeonucnlsmbeomrrwt`, a different PSG app's DB) —
  using those MCP tools here would operate on the wrong database entirely.
- **`service_role` key never touches the browser** — anything needing elevated Auth admin
  privileges (create/delete a login) goes through a server-side Supabase Edge Function, not
  client-side Supabase calls.
- **Username login is a UI layer over email-based Auth, not a schema replacement** — Supabase
  Auth still requires an email internally; `username_to_email()` just resolves a typed username
  to its real/synthetic backing email before `signInWithPassword`. Real email remains an
  internal implementation detail for accounts created via the app's own Add-User form
  (synthetic `<username>@psg-cmms.local` unless a real email is explicitly supplied).
- **Non-login Technicians are a separate roster, not a cut-down Profile** — deliberately modeled
  as their own `technicians` table (not a flag on `profiles`) so they never need Auth
  credentials at all, while still being fully usable for WO assignment and labor-cost tracking.
  Every place a person can be picked (WO assign, WO labor) now encodes which of the two tables a
  selection came from (`p:<id>` vs `t:<id>`) so the correct one of two mutually-exclusive FK
  columns gets written — this pattern should be followed for any future "pick a person" UI.
- **Craft/designation on Technicians is free text with auto-create, not a restricted dropdown**
  — the user explicitly rejected a `<select>` limited to the existing Crafts/Trades list in
  favor of free-text-with-autocomplete that creates a new craft row on the fly if needed. Don't
  revert to a closed dropdown without the user asking.
- **Deleting is "hard delete" where the DB allows it, with protective constraints where it
  doesn't** — PM Plans, spare parts, and users can all be hard-deleted (not just soft-disabled),
  but the schema protects historically-referenced data via `on delete restrict`
  (`work_order_parts.part_id`) or preserves it via `on delete set null`
  (`work_orders.pm_plan_id`, most FKs to `profiles`/`technicians`). Any future "delete X" feature
  should follow this same pattern — check the FK's delete behavior before assuming a delete
  button is safe to add blindly.
- **Destructive bulk actions (Delete All) are admin-gated** — PM Plans delete-all requires
  `isManager()`; Spare Parts delete/delete-all requires the stricter `isAdmin()`
  (`super_admin`/`management` only), per explicit user request this session ("deleting only by
  super admin or management").

---

## 15. Environment and Setup

- **First-time setup:** paste the Supabase anon/publishable key into
  `const SUPABASE_ANON_KEY = "..."` near the top of `public/index.html`'s `<script>` block (the
  value is already set in the committed file — this step only matters if rotating the key).
  Variable names: `SUPABASE_URL`, `SUPABASE_ANON_KEY` (hardcoded in `index.html`, not read from
  an env file at runtime — there is no build step to inject env vars). `.env.example` documents
  `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` as a leftover from the original Vite scaffold;
  not actually used by the current static-file app.
- **No secrets in this repo or this handoff** — the anon/publishable key committed in
  `index.html` is Supabase's "safe to expose publicly" key by design (RLS enforces real access
  control); the `service_role` key is never stored in the repo and is injected automatically
  into Edge Function environments by Supabase itself.
- **Local development:** `npm install` then `npm run dev` (`wrangler dev`, serves
  `public/index.html` locally) — no build step, edit the HTML file directly and refresh.
- **Deploy:** push to `main` on GitHub — Cloudflare Pages auto-deploys within a minute or two.
  Nothing else to run. (`npm run deploy` / `wrangler.toml` are unused leftovers from an earlier,
  separate Cloudflare Workers deployment of the same code — safe to ignore.)
- **Database migrations:** run each numbered file in `supabase/migrations/`, in order, once
  each, in the Supabase Dashboard's SQL Editor for project `hrtkrkhcizkqivnldzfj`. Several are
  explicitly marked **not safe to re-run** (0009, 0012, 0013, 0017 table-creation parts, 0018
  constraint-creation part) — check each file's own comment/README entry before re-running
  anything.
- **Edge Functions:** `admin-create-user` and `admin-delete-user`, deployed via the Supabase
  Dashboard → Edge Functions → paste code under the Code tab → Deploy (the user's confirmed
  working method; CLI deploy is documented as an alternative but not what's actually been used).
  No secrets to configure by hand — `SUPABASE_URL`/`SUPABASE_SERVICE_ROLE_KEY` are auto-injected.
- **Required local tooling for a Claude session working on this repo:** Node.js (for the JS
  syntax-check one-liner used before every commit — no other use of Node locally), git with
  push access to the GitHub remote, and the device-bridge file tools for syncing
  `public/index.html` to the user's `Y:\-oldMunis\Improvements\PSG Maintenance\` folder after
  every change (in addition to, not instead of, the git push).
- **Git:** single branch `main`, no CI beyond Cloudflare Pages' own build/deploy. Latest commit
  as of this handoff: `796a772` ("Add CSV import/export and delete (single + all) to Spare Parts
  inventory"). Working tree clean at handoff time.

---

## 16. Handoff Changelog

| Item | Previous status | Current status | Change / evidence |
|---|---|---|---|
| Project handoff document | Did not exist | Created | This is handoff 1 — no prior handoff to compare against |
| "permission denied for table profiles" bug | Open (from before this session) | Fixed | Migration 0015; user-confirmed |
| Login method | Email/full login ID | Username | Migration 0016; user-verified |
| User deletion | Not possible in-app | Possible | New Edge Function + UI button; user-verified |
| Non-login workforce tracking | Not possible | Possible | New `technicians` table; user-verified |
| WO assignment scope | Logged-in staff only | Staff + non-login technicians | Migration 0018; indirectly verified |
| Required-craft field on WO | Present | Removed | User-requested; grep-verified clean |
| Labor cost on Production Restart | Manual entry only | Auto-filled from logged labor | Code shipped; not yet user-verified |
| PM Plans deletion | Not possible | Possible (single + bulk) | Code shipped; not yet user-verified |
| Spare Parts import/export | Not possible | Possible (CSV) | Code shipped; not yet user-verified |
| Spare Parts deletion | Not possible | Possible (single + bulk, admin-only) | Code shipped; not yet user-verified |
| Super admin visibility in Staff lists | Shown | Hidden | Code shipped; not yet user-verified |
| "Technicians (no login)" label in WO dropdowns | Shown verbatim | Renamed to "Technician" | Code shipped; not yet user-verified |

---

## 17. Important Warnings

- **Do not use `mcp__SupaBase__*` tools against this project in this environment** — they are
  bound to a different Supabase project entirely. Using them here risks reading or, worse,
  writing to the wrong database. All PSG-CMMS schema work must go through `.sql` migration
  files the user runs by hand.
- **Never commit or display the `service_role` key.** It's already correctly kept out of the
  repo and client code — keep it that way in any future Edge Function.
- **Several migrations are not safe to re-run** (see §15) — always check a migration's own
  comment and the matching README entry before suggesting the user re-run anything.
- **The README "Known gaps" section is stale** (see §13) — do not trust it as a current list of
  unbuilt features; cross-check against §10/§11 of this handoff or the actual migration list
  instead.
- **"UI not good" is a known, deliberately deferred item** — do not start unsolicited visual
  redesign work; the user said they'd raise it later with specifics.
- **Build order preference:** the user has asked for changes to be delivered "one at a time" —
  avoid bundling multiple unrelated feature requests into a single unreviewed pass when the user
  is actively testing each change via screenshots.
- **FK delete behavior varies by table** — before adding any new "delete X" button, check
  whether referencing tables use `on delete restrict`, `set null`, or `cascade` (see §14) so the
  UI can anticipate and explain a restricted delete rather than surfacing a raw Postgres error.

---

## 18. Git and Session Information

- **Branch:** `main` (only branch).
- **Latest commit:** `796a772` — "Add CSV import/export and delete (single + all) to Spare
  Parts inventory".
- **Uncommitted changes at handoff time:** none (working tree clean, confirmed via
  `git status`) other than this new `handoff1.md` file itself.
- **Remote:** `origin` → `https://github.com/GIGOGOOFYY/psg-cmms` (GitHub reports the repo was
  renamed/moved to `GIGOGOOFYY/PSG-CMMS`; pushes to the old URL still succeed via redirect).
- **This session's summary:** continued from a prior session (EOQ/ROP feature) through a string
  of user-reported issues and feature requests: user-creation 403 diagnosis/fix, delete-user,
  username login, non-login technicians (with a craft-field UX correction mid-build), WO
  assign/labor grouping + Required-craft removal + labor-cost auto-fill, hiding super_admin from
  staff lists + relabeling the technician group, PM Plans delete (single/all), and Spare Parts
  CSV import/export + delete (single/all). Every change was pushed to GitHub, synced to the
  user's `Y:\-oldMunis\Improvements\PSG Maintenance\` folder, and (where applicable) paired with
  a README update, following this project's established delivery pattern.
- **Handoff created:** 2026-12-11. **Previous handoff version:** none. **This version:** 1.

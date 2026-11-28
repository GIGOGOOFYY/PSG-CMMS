# PSG CMMS

Maintenance Management System for Pakistan Safety Glass — asset registry, breakdown
reporting, work orders, and reliability KPIs (MTTR / MTBF / MTTF / MTTD / MTTA / Availability).

Built the same way as PSG's other internal web apps (CRM, Production Planning, Windows
Quotation): a single `public/index.html` file — vanilla JS, no build step — talking
directly to Supabase from the browser, deployed as a Cloudflare Worker serving static
assets.

## Stack

- **Frontend:** one HTML file (`public/index.html`), Supabase JS loaded from CDN. No npm
  build, no bundler, no `node_modules` needed to run the app itself — only to deploy it.
- **Database/Auth:** Supabase (Postgres + Row Level Security), project `hrtkrkhcizkqivnldzfj`
  (`https://hrtkrkhcizkqivnldzfj.supabase.co`) — separate from the CRM's Supabase project.
- **Hosting:** Cloudflare Workers, static assets (`wrangler.toml` → `[assets]`), connected to
  this GitHub repo for auto-deploy on push.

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

Run them in order, once each, in the Supabase SQL Editor.

## Local development

```
npm install
npm run dev     # wrangler dev — serves public/index.html locally
```

No build step: edit `public/index.html` directly and refresh the browser.

## Deploy

Push to `main` on GitHub (Cloudflare Pages/Workers auto-deploys), or run:

```
npm run deploy
```

## Domain model (see `supabase/migrations/0001_init_schema.sql` for full detail)

- **Assets** — parent/child hierarchy, criticality, status, department/production line.
- **Work Orders** — one table for every maintenance event type. A breakdown report is a
  work order with `origin = 'breakdown_report'` and `work_type` of `corrective` or
  `emergency` (set automatically from priority). The full timestamp chain
  (`failure_at` → `detected_at` → `acknowledged_at` → `arrived_at` → `repair_started_at` →
  `repair_completed_at` → `verified_at` → `production_restart_at` → `closed_at`) is what
  makes MTTR/MTTA/MTTD/MTBF/Availability computable without guessing.
- **PM Plans** — calendar, meter, or production-cycle triggered preventive maintenance.
- **Spare Parts / Vendors** — inventory with reorder levels.

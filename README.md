# PSG-CMMS

Computerized Maintenance Management System for Pakistan Safety Glass — manages
machines, breakdowns, preventive/corrective maintenance, spare parts, and
reliability KPIs (MTTR, MTBF, MTTD, MTTA, Availability).

## Stack

- **Frontend:** React + TypeScript + Vite, deployed on **Cloudflare Pages**
- **Database:** **Supabase** (Postgres + Auth + Storage + Realtime), project `hrtkrkhcizkqivnldzfj`
- **Hosting/backend functions:** Cloudflare Pages / Workers
- **Source control:** GitHub (`GIGOGOOFYY/PSG-CMMS`)

## Local development

```bash
npm install
cp .env.example .env   # fill in VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY
npm run dev
```

## Database schema

The full initial schema lives in `supabase/migrations/0001_init_schema.sql`.
Apply it via the Supabase SQL Editor (or `supabase db push` once the CLI is
wired up). It creates:

- `profiles` (10 roles: super_admin, management, maintenance_manager, …)
- `locations` and `assets` (parent-child hierarchy, QR-ready `asset_code`)
- `pm_plans` (calendar / meter / production-cycle triggers)
- `work_orders` (covers breakdown/corrective/emergency/preventive/inspection,
  with the full timestamp chain needed for KPI calculation)
- `spare_parts`, `vendors`, `work_order_parts`, `stock_transactions`
- Two views: `v_work_order_kpis` and `v_asset_reliability` — query these
  directly for dashboards rather than recomputing KPI math in the frontend.

After running the migration, create your first login in
**Supabase → Authentication → Users**, then insert a matching row into
`profiles` with `role = 'super_admin'` using that user's UID.

## Deployment

Connect this repo to **Cloudflare Pages**:
- Build command: `npm run build`
- Build output directory: `dist`
- Environment variables: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`

`public/_redirects` is already set up for client-side routing (React Router).

## Project vision & build context

See the full requirements and research write-up in the "PSG Maintenance
Software" claude.ai Project (`cmms-vision-and-context.md`) — covers the KPI
formulas, reference-repo comparison, and phased build plan.

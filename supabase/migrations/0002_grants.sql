-- ============================================================================
-- PSG-CMMS — role grants
--
-- Tables created via the SQL Editor don't automatically pick up the baseline
-- privileges Supabase's dashboard-created tables get by default. Without
-- these GRANTs, PostgREST returns 403 "insufficient_privilege" for every
-- request from the authenticated/anon roles, before RLS policies are even
-- evaluated. RLS (already enabled in 0001) still restricts row access on
-- top of this — this migration only unlocks the table/view/sequence level.
-- ============================================================================

grant usage on schema public to anon, authenticated;

grant select, insert, update, delete
  on all tables in schema public
  to authenticated;

-- Read-only KPI views only need select
grant select on public.v_work_order_kpis to authenticated;
grant select on public.v_asset_reliability to authenticated;

grant usage, select on all sequences in schema public to authenticated;

-- Make sure any tables/sequences added later keep working without a repeat of this fix
alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public
  grant usage, select on sequences to authenticated;

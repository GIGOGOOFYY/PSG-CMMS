-- ----------------------------------------------------------------------------
-- 0015: Fix missing table/sequence/function grants.
--   The admin-create-user Edge Function (using the service_role key) was
--   getting "permission denied for table profiles" even though service_role
--   normally bypasses RLS and has full grants by default. That means the
--   standard Supabase default grants on the public schema were missing or
--   got reverted at some point — re-apply them explicitly, and make sure
--   every future table in public gets them too.
--   Safe to re-run any time.
-- ----------------------------------------------------------------------------

grant usage on schema public to postgres, anon, authenticated, service_role;

grant all on all tables in schema public to postgres, anon, authenticated, service_role;
grant all on all sequences in schema public to postgres, anon, authenticated, service_role;
grant all on all routines in schema public to postgres, anon, authenticated, service_role;

alter default privileges in schema public grant all on tables to postgres, anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to postgres, anon, authenticated, service_role;
alter default privileges in schema public grant all on routines to postgres, anon, authenticated, service_role;

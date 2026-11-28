-- ============================================================================
-- PSG-CMMS — Admin & profile support
-- Run this once in the Supabase SQL Editor, after 0001/0002/0003.
--
-- Adds:
--   1. An `email` column on profiles (so the app can show "who" without
--      touching the protected auth.users table from the client).
--   2. A trigger that auto-creates a profiles row whenever an admin creates
--      a new user in Supabase Dashboard -> Authentication -> Users -> Add
--      user (default role: machine_operator, is_active: true). The admin
--      then just edits that user's role/department in the app's Admin page.
--   3. An RLS policy letting managers (super_admin / management /
--      maintenance_manager / maintenance_supervisor) update ANY profile
--      (role, department, is_active, full_name) — the existing
--      profiles_update_own policy only ever allowed editing your own row.
-- ============================================================================

alter table public.profiles add column if not exists email text;

create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer
as $$
begin
  insert into public.profiles (id, full_name, email, role, is_active)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    new.email,
    'machine_operator',
    true
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Backfill email for any profiles created before this migration
update public.profiles p
set email = u.email
from auth.users u
where p.id = u.id and p.email is null;

drop policy if exists "profiles_update_managers" on public.profiles;
create policy "profiles_update_managers" on public.profiles
  for update using (public.is_manager_or_above());

-- ----------------------------------------------------------------------------
-- 0016: Username-based login.
--   Instead of typing a full email address, users log in with a short
--   username (e.g. "Munis"). The Supabase Auth client still needs an email
--   to sign in with under the hood, so a public, read-only RPC resolves
--   username -> backing email just before sign-in; nothing else about the
--   account is exposed by it.
-- ----------------------------------------------------------------------------

alter table public.profiles add column if not exists username text;
create unique index if not exists profiles_username_unique_idx
  on public.profiles (lower(username)) where username is not null;

-- Backfill a username for every existing profile that doesn't have one yet,
-- preferring a slug of full_name (what people actually want to type), falling
-- back to the email's local part, and disambiguating collisions with a
-- numeric suffix.
do $$
declare
  r record;
  base text;
  candidate text;
  i int;
begin
  for r in select id, full_name, email from public.profiles where username is null loop
    base := lower(regexp_replace(coalesce(r.full_name, ''), '[^a-zA-Z0-9]+', '', 'g'));
    if base = '' then
      base := lower(regexp_replace(split_part(coalesce(r.email, ''), '@', 1), '[^a-zA-Z0-9]+', '', 'g'));
    end if;
    if base = '' then
      base := 'user';
    end if;
    candidate := base;
    i := 0;
    while exists (
      select 1 from public.profiles p2
      where lower(p2.username) = lower(candidate) and p2.id <> r.id
    ) loop
      i := i + 1;
      candidate := base || i::text;
    end loop;
    update public.profiles set username = candidate where id = r.id;
  end loop;
end $$;

alter table public.profiles alter column username set not null;

-- Update the auto-create-profile trigger (from 0004) so a user created
-- directly in Supabase Dashboard -> Authentication -> Users also gets a
-- username, not just app-created ones.
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer
as $$
declare
  base text;
  candidate text;
  i int;
begin
  base := lower(regexp_replace(coalesce(new.raw_user_meta_data->>'full_name', ''), '[^a-zA-Z0-9]+', '', 'g'));
  if base = '' then
    base := lower(regexp_replace(split_part(coalesce(new.email, ''), '@', 1), '[^a-zA-Z0-9]+', '', 'g'));
  end if;
  if base = '' then
    base := 'user';
  end if;
  candidate := base;
  i := 0;
  while exists (select 1 from public.profiles where lower(username) = lower(candidate)) loop
    i := i + 1;
    candidate := base || i::text;
  end loop;

  insert into public.profiles (id, full_name, email, role, is_active, username)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    new.email,
    'machine_operator',
    true,
    candidate
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Resolve a username to its backing auth email. SECURITY DEFINER so it can
-- read profiles even though anon/authenticated have no RLS-granted SELECT on
-- this table pre-login; returns only the email string (or null), and only
-- for active accounts.
create or replace function public.username_to_email(p_username text)
returns text
language sql
security definer
stable
set search_path = public
as $$
  select email from public.profiles
  where lower(username) = lower(trim(p_username)) and is_active = true
  limit 1;
$$;

grant execute on function public.username_to_email(text) to anon, authenticated;

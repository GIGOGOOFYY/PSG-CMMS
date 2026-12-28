-- Admin-configurable page/module access per role, so an admin can restrict which
-- top-level pages a role sees in the app without a code change — e.g. storekeepers
-- only needing Requisitions, not Assets/Work Orders/PM Plans/Reports/etc.
--
-- Scope: this governs the APP's navigation and routing only (what's shown in the
-- sidebar and which pages can be opened). It does NOT change row-level security —
-- what a role can actually read or write in the database is unaffected and still
-- governed by the existing RLS policies. A restricted module is hidden in the UI,
-- not locked down at the API level.

create or replace function public.is_admin()
returns boolean language sql stable as $$
  select public.current_user_role() in ('super_admin', 'management');
$$;

create table public.module_access (
  role public.user_role not null,
  module_id text not null,
  can_view boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key (role, module_id)
);

alter table public.module_access enable row level security;

create policy "module_access_select_all" on public.module_access
  for select using (true);
create policy "module_access_write_admins" on public.module_access
  for all using (public.is_admin()) with check (public.is_admin());

grant select on public.module_access to authenticated;
grant insert, update, delete on public.module_access to authenticated;

-- Seed the full role x module matrix so the admin console's grid always has a
-- row to check/uncheck for every combination, and the app never has to guess a
-- default for a pair it hasn't seen yet. Every role keeps full access to every
-- module except storekeeper, who — per how Store actually uses this app — is
-- scoped down to Requisitions only; an admin can widen or narrow any of this
-- later from Admin -> Access.
insert into public.module_access (role, module_id, can_view)
select r.role, m.module_id,
  case when r.role = 'storekeeper' and m.module_id <> 'requisitions' then false else true end
from (
  select unnest(enum_range(null::public.user_role)) as role
) r
cross join (
  values ('dashboard'), ('assets'), ('work-orders'), ('pm-plans'),
         ('requisitions'), ('utility-logs'), ('reports'), ('statistics')
) as m(module_id)
on conflict (role, module_id) do nothing;

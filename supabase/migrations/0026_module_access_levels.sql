-- Upgrade module_access from a plain view/hide boolean to a 3-level access
-- level (none / view / full), so "who can see a page" and "who can add/edit/
-- delete on it" are no longer the same question. A role set to "view" can
-- open a page but every add/edit/delete action on it is hidden for that role;
-- "full" behaves as before. Still app-level only — row-level security is
-- unchanged.

alter table public.module_access
  add column if not exists access_level text;

update public.module_access
set access_level = case when can_view then 'full' else 'none' end
where access_level is null;

alter table public.module_access
  alter column access_level set not null,
  alter column access_level set default 'full';

alter table public.module_access
  add constraint module_access_level_chk check (access_level in ('none', 'view', 'full'));

alter table public.module_access
  drop column if exists can_view;

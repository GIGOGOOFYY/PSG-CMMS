-- Link a spare part to the specific machine/asset it's normally used on (optional —
-- many parts, like generic fasteners or cable, aren't tied to one machine).
-- Safe to run once; adding a nullable column is a no-op on existing rows.

alter table public.spare_parts
  add column if not exists asset_id uuid references public.assets(id) on delete set null;

create index if not exists idx_spare_parts_asset on public.spare_parts(asset_id);

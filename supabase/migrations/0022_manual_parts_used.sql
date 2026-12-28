-- Drop the Inventory module (Spare Parts / Reorder Planning / Vendors) and Locations
-- from the app's workflow. Work Orders no longer pick a part from a catalog — the
-- part used is now typed in free-text directly on the work order.
--
-- This migration does NOT drop public.spare_parts, public.vendors, public.locations
-- or public.stock_transactions — only decouples work_order_parts from them. Those
-- tables (and any data already in them) are left in place untouched, in case the data
-- is wanted again later; they're just no longer read or written by the app's UI.

-- work_order_parts.part_id used to be a required FK into spare_parts. Make it
-- optional and add a free-text part_name so a part can be logged without a
-- catalog entry at all.
alter table public.work_order_parts
  alter column part_id drop not null,
  add column if not exists part_name text;

alter table public.work_order_parts
  add constraint work_order_parts_name_or_catalog_chk
  check (part_id is not null or part_name is not null);

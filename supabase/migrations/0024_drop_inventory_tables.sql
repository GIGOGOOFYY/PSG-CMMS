-- Finish removing the old Inventory module: actually drop spare_parts, vendors,
-- stock_transactions, and locations now that 0022/0023 have moved parts-used to
-- free-text and nothing in the app reads or writes these tables any more.
--
-- Safety steps before dropping anything:
--  1. Backfill work_order_parts.part_name for any older row that still only has
--     a part_id (created before 0022 switched to free-text), so that historical
--     "parts used" data isn't silently lost when spare_parts goes away.
--  2. Drop work_order_parts.part_id (and its now-pointless check constraint) —
--     part_name is the only way a part is recorded from here on.
--  3. Drop assets.location_id — the Locations page was removed in an earlier
--     session and this column was confirmed to be unread/unwritten by the app.
--  4. Drop the tables themselves, in dependency order (stock_transactions and
--     work_order_parts' old FK depend on spare_parts; spare_parts depends on
--     vendors; locations is self-contained). `cascade` is a backstop in case
--     anything above was missed, not the primary mechanism.

-- 1. Backfill part_name from the spare_parts catalog for any row that predates
--    the free-text change and would otherwise lose its part reference.
update public.work_order_parts wop
set part_name = sp.name
from public.spare_parts sp
where wop.part_id = sp.id
  and wop.part_name is null;

-- 2. Drop the catalog link; part_name is now required (every row has one after
--    the backfill above — this migration fails loudly instead of silently if
--    that's somehow not true, which is what we want here).
alter table public.work_order_parts
  drop constraint if exists work_order_parts_name_or_catalog_chk;

alter table public.work_order_parts
  drop column if exists part_id;

alter table public.work_order_parts
  alter column part_name set not null;

-- 3. Drop the unused Locations link on assets.
alter table public.assets
  drop column if exists location_id;

-- 4. Drop the tables.
drop table if exists public.stock_transactions cascade;
drop table if exists public.spare_parts cascade;
drop table if exists public.vendors cascade;
drop table if exists public.locations cascade;

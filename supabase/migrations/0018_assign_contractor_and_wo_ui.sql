-- ----------------------------------------------------------------------------
-- 0018: Let a work order be assigned to a non-login technician too.
--   "Assign technician" previously only offered logged-in staff (profiles).
--   Non-login technicians (0017) do the same field repairs, so they need to
--   be assignable as well — via a separate column, same pattern as
--   work_order_labor.contractor_id, so a work order points at exactly one
--   of assigned_to (staff) / assigned_contractor_id (technician), never both.
-- ----------------------------------------------------------------------------

alter table public.work_orders
  add column if not exists assigned_contractor_id uuid references public.technicians(id) on delete set null;

alter table public.work_orders
  add constraint work_orders_one_assignee_chk
  check (not (assigned_to is not null and assigned_contractor_id is not null));

create index if not exists idx_wo_assigned_contractor on public.work_orders(assigned_contractor_id);

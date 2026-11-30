-- ============================================================================
-- PSG-CMMS — Allow deleting a work order (admin only)
-- Run this once in the Supabase SQL Editor, after 0001-0005.
--
-- work_orders had no delete policy at all (RLS enabled, no policy = no one
-- can delete, regardless of role). This adds one restricted to super_admin /
-- management — a notch above the "manager" tier that can already cancel a
-- work order, since deleting removes the row (and, via ON DELETE CASCADE,
-- its parts/labor/status-log rows) permanently rather than just closing it
-- out with a status.
-- ============================================================================

create policy "work_orders_delete_admins" on public.work_orders
  for delete using (public.current_user_role() in ('super_admin', 'management'));

-- ----------------------------------------------------------------------------
-- 0011: True background PM scheduler.
--   Moves "Generate Due Work Orders" from a button someone has to click
--   into a database-scheduled job (pg_cron) that runs automatically every
--   night, so overdue PM plans turn into work orders without anyone
--   opening the app.
--
--   Logic mirrors the existing client-side generateDueWorkOrders() in
--   public/index.html exactly (calendar-based plans only — meter-based
--   plans still require a meter reading and aren't auto-advanced here,
--   same as the manual button today).
-- ----------------------------------------------------------------------------

create or replace function public.generate_due_pm_work_orders() returns integer
language plpgsql security definer as $$
declare
  plan record;
  created_count integer := 0;
  wo_now timestamptz := now();
  next_due timestamptz;
begin
  for plan in
    select * from public.pm_plans
    where is_active and next_due_at is not null and next_due_at <= wo_now
  loop
    insert into public.work_orders (
      asset_id, pm_plan_id, work_type, origin, status, priority, title,
      description, failure_at, detected_at
    ) values (
      plan.asset_id, plan.id, 'preventive', 'pm_schedule', 'open', 'medium',
      'PM: ' || plan.name, plan.description, wo_now, wo_now
    );
    created_count := created_count + 1;

    next_due := null;
    if plan.trigger_type = 'calendar' and plan.interval_days is not null then
      next_due := coalesce(plan.next_due_at, wo_now) + (plan.interval_days || ' days')::interval;
    end if;

    update public.pm_plans
      set last_generated_at = wo_now, next_due_at = next_due
      where id = plan.id;
  end loop;

  return created_count;
end;
$$;

comment on function public.generate_due_pm_work_orders() is
  'Creates a work order for every active, calendar-based PM plan whose next_due_at has passed, then rolls next_due_at forward. Called nightly by the pg_cron job below, and still callable manually (e.g. select public.generate_due_pm_work_orders();) if you want to force a run.';

-- Schedule it to run every night at 01:00 Asia/Karachi (20:00 UTC).
create extension if not exists pg_cron;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'generate-due-pm-work-orders') then
    perform cron.unschedule('generate-due-pm-work-orders');
  end if;
end $$;

select cron.schedule(
  'generate-due-pm-work-orders',
  '0 20 * * *',
  $$select public.generate_due_pm_work_orders();$$
);

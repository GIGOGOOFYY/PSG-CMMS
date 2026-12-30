-- 0023 defined check_requisition_reminders() and tried to schedule it
-- nightly via pg_cron, but the schedule never actually took effect on
-- this project (manually calling the function worked fine and produced
-- 12 correct notifications for 3 overdue requisitions, so the function
-- itself was never the problem -- only the nightly trigger was missing).
-- This re-enables the extension and re-creates the schedule idempotently.

create extension if not exists pg_cron;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'check-requisition-reminders') then
    perform cron.unschedule('check-requisition-reminders');
  end if;
end $$;

-- Runs nightly at 08:00 Asia/Karachi (03:00 UTC).
select cron.schedule(
  'check-requisition-reminders',
  '0 3 * * *',
  $$select public.check_requisition_reminders();$$
);

-- Verify: should return exactly one row named check-requisition-reminders.
select jobid, jobname, schedule, active from cron.job where jobname = 'check-requisition-reminders';

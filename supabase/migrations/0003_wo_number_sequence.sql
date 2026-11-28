-- ============================================================================
-- PSG-CMMS — auto-generate work order numbers (WO-2026-00001, ...)
-- so the frontend never has to invent/guess a unique wo_number itself.
-- ============================================================================

create sequence if not exists public.wo_number_seq start 1;

create or replace function public.set_wo_number()
returns trigger
language plpgsql
as $$
begin
  if new.wo_number is null then
    new.wo_number := 'WO-' || to_char(now(), 'YYYY') || '-' ||
      lpad(nextval('public.wo_number_seq')::text, 5, '0');
  end if;
  return new;
end;
$$;

drop trigger if exists trg_set_wo_number on public.work_orders;
create trigger trg_set_wo_number
  before insert on public.work_orders
  for each row execute function public.set_wo_number();

grant usage, select on public.wo_number_seq to authenticated;

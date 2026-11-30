-- ============================================================================
-- PSG-CMMS — Import PM Plans from Maintenance_Tracker.xlsx
-- Run this once in the Supabase SQL Editor, after 0001-0007.
--
-- Brings over every recurring task from the Excel PM tracker as a PM Plan,
-- one per machine (a tracker row like "Cutting" that covered CT-01 and CT-02
-- together becomes two separate plans, one per asset — this is how the rest
-- of the app already expects PM plans to work: one per asset).
--
-- Frequency -> interval_days mapping used: Daily=1, Weekly=7, Fortnightly=14,
-- Monthly=30, Quarterly=91, Half Yearly=182, Yearly=365.
--
-- next_due_at is NOT the tracker's original start date (most of those are in
-- 2024/2025 and the tracker's "X" marks show the work has been happening all
-- along) — it's rolled forward from that start date, in steps of the task's
-- own interval, to the next occurrence on/after today (2026-11-30), so nothing
-- floods in as "overdue" the moment this runs.
--
-- Several tracker rows name equipment this project didn't have as an Asset yet
-- (compressors, generators, transformer, L.T room, hoist cranes, AC units,
-- UPS) — this creates those as new assets first, under a "Facility/Utility/
-- Electrical" department, so the PM plans below have something to attach to.
-- Edit their category/department/criticality afterwards if these guesses are
-- off — they're a reasonable starting point, not a precise classification.
-- ============================================================================

-- 1. New facility/utility assets (skipped if the asset_code already exists)
insert into public.assets (asset_code, name, category, department, status, criticality) values
  ('COMP-GA30', 'Compressor GA-30', 'Compressor', 'Utility', 'operational', 'medium'),
  ('COMP-GA15', 'Compressor GA-15', 'Compressor', 'Utility', 'operational', 'medium'),
  ('COMP-GA75', 'Compressor GA-75', 'Compressor', 'Utility', 'operational', 'medium'),
  ('ELE-TRANS1', 'Main Transformer', 'Transformer', 'Electrical', 'operational', 'high'),
  ('GEN-BACKUP', 'Backup Generator', 'Generator', 'Electrical', 'operational', 'high'),
  ('GEN-OFFICE', 'Office Generator', 'Generator', 'Electrical', 'operational', 'medium'),
  ('GEN-CAT', 'Caterpillar Generator', 'Generator', 'Electrical', 'operational', 'high'),
  ('ELE-LTROOM', 'L.T Room', 'Electrical Room', 'Electrical', 'operational', 'high'),
  ('UTIL-ENGPUMP', 'Engine Pump', 'Fire Pump', 'Utility', 'operational', 'high'),
  ('CRANE-5T', 'Hoist Crane 5 Ton', 'Crane', 'Utility', 'operational', 'medium'),
  ('CRANE-10T', 'Hoist Crane 10 Ton', 'Crane', 'Utility', 'operational', 'medium'),
  ('CRANE-QC', 'Hoist Crane - QC Gate', 'Crane', 'Quality Control', 'operational', 'medium'),
  ('HVAC-AC1', 'Air Conditioning Units', 'HVAC', 'Facility', 'operational', 'low'),
  ('ELE-UPS1', 'UPS (Bending/Cutting/Tempering/Aluminium)', 'UPS', 'Electrical', 'operational', 'high')
on conflict (asset_code) do nothing;

-- 2. PM Plans, one row per (asset, task)
insert into public.pm_plans (asset_id, name, description, trigger_type, interval_days, next_due_at, is_active)
select a.id, v.name, v.description, 'calendar', v.interval_days, v.next_due_at, true
from (values
  ('CT-01', 'Cleaning', 'Imported from Maintenance Tracker — Cutting / Daily', 1, '2026-11-30'::timestamptz),
  ('CT-02', 'Cleaning', 'Imported from Maintenance Tracker — Cutting / Daily', 1, '2026-11-30'::timestamptz),
  ('CT-01', 'Lubrication', 'Imported from Maintenance Tracker — Cutting / Weekly', 7, '2026-12-02'::timestamptz),
  ('CT-02', 'Lubrication', 'Imported from Maintenance Tracker — Cutting / Weekly', 7, '2026-12-02'::timestamptz),
  ('CT-01', 'Electrical Panel Cleaning', 'Imported from Maintenance Tracker — Cutting / Fortnightly', 14, '2026-12-02'::timestamptz),
  ('CT-02', 'Electrical Panel Cleaning', 'Imported from Maintenance Tracker — Cutting / Fortnightly', 14, '2026-12-02'::timestamptz),
  ('CT-01', 'Servo belt tightening', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Servo belt tightening', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Pneumatic tubing replacement', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Pneumatic tubing replacement', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Vacuum Pump Filter', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-06-29'::timestamptz),
  ('CT-02', 'Vacuum Pump Filter', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-06-29'::timestamptz),
  ('CT-01', 'Mechanical Stoppers', 'Imported from Maintenance Tracker — Cutting / Half Yearly', 182, '2026-12-27'::timestamptz),
  ('CT-02', 'Mechanical Stoppers', 'Imported from Maintenance Tracker — Cutting / Half Yearly', 182, '2026-12-27'::timestamptz),
  ('CT-01', 'Vacuum pump oil', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Vacuum pump oil', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Vacuum Cups', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Vacuum Cups', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Machine Leveling', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Machine Leveling', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Hydraulic Oils', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Hydraulic Oils', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Cutting oil solenoid valve', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Cutting oil solenoid valve', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Bolt Tightening', 'Imported from Maintenance Tracker — Cutting / Quarterly', 91, '2026-12-30'::timestamptz),
  ('CT-02', 'Bolt Tightening', 'Imported from Maintenance Tracker — Cutting / Quarterly', 91, '2026-12-30'::timestamptz),
  ('CT-01', 'Program Backups', 'Imported from Maintenance Tracker — Cutting / Quarterly', 91, '2026-12-30'::timestamptz),
  ('CT-02', 'Program Backups', 'Imported from Maintenance Tracker — Cutting / Quarterly', 91, '2026-12-30'::timestamptz),
  ('CT-01', 'Earthing Value check', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Earthing Value check', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Cleaning of main motors', 'Imported from Maintenance Tracker — Cutting / Monthly', 30, '2026-12-22'::timestamptz),
  ('CT-02', 'Cleaning of main motors', 'Imported from Maintenance Tracker — Cutting / Monthly', 30, '2026-12-22'::timestamptz),
  ('CT-01', 'Greasing of main bearings', 'Imported from Maintenance Tracker — Cutting / Half Yearly', 182, '2026-12-30'::timestamptz),
  ('CT-02', 'Greasing of main bearings', 'Imported from Maintenance Tracker — Cutting / Half Yearly', 182, '2026-12-30'::timestamptz),
  ('CT-01', 'Replacement of rubber coupling', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Replacement of rubber coupling', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Replacement of Control fuses', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Replacement of Control fuses', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-01', 'Replacement of Chains and Sprocket', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('CT-02', 'Replacement of Chains and Sprocket', 'Imported from Maintenance Tracker — Cutting / Yearly', 365, '2027-01-01'::timestamptz),
  ('GR-02', 'Check Lubrication Bottle oil level', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-03', 'Check Lubrication Bottle oil level', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-04', 'Check Lubrication Bottle oil level', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-02', 'Bottle oil circulation start', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-03', 'Bottle oil circulation start', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-04', 'Bottle oil circulation start', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-02', 'Check the motor vibrations', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-03', 'Check the motor vibrations', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-04', 'Check the motor vibrations', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-02', 'Bearings right side lubrication', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-03', 'Bearings right side lubrication', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-04', 'Bearings right side lubrication', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-02', 'Bearings Left side lubrication', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-03', 'Bearings Left side lubrication', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-04', 'Bearings Left side lubrication', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-02', 'Check Brush water circulation', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-03', 'Check Brush water circulation', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-04', 'Check Brush water circulation', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-12-02'::timestamptz),
  ('GR-02', 'Water pump vibration check', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-03', 'Water pump vibration check', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-04', 'Water pump vibration check', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-02', 'Check gear box oil level', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-11-30'::timestamptz),
  ('GR-03', 'Check gear box oil level', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-11-30'::timestamptz),
  ('GR-04', 'Check gear box oil level', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-11-30'::timestamptz),
  ('GR-02', 'Water line cleaning', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-11-30'::timestamptz),
  ('GR-03', 'Water line cleaning', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-11-30'::timestamptz),
  ('GR-04', 'Water line cleaning', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Weekly', 7, '2026-11-30'::timestamptz),
  ('GR-02', 'Replace bearing of right side belt', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Yearly', 365, '2027-10-22'::timestamptz),
  ('GR-03', 'Replace bearing of right side belt', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Yearly', 365, '2027-10-22'::timestamptz),
  ('GR-04', 'Replace bearing of right side belt', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Yearly', 365, '2027-10-22'::timestamptz),
  ('GR-02', 'Replace bearing of left side belt', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Yearly', 365, '2027-10-22'::timestamptz),
  ('GR-03', 'Replace bearing of left side belt', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Yearly', 365, '2027-10-22'::timestamptz),
  ('GR-04', 'Replace bearing of left side belt', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Yearly', 365, '2027-10-22'::timestamptz),
  ('GR-02', 'Loading side and unloading side level check', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Monthly', 30, '2026-12-16'::timestamptz),
  ('GR-03', 'Loading side and unloading side level check', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Monthly', 30, '2026-12-16'::timestamptz),
  ('GR-04', 'Loading side and unloading side level check', 'Imported from Maintenance Tracker — ZXM # 1  & 2 & Suntech / Monthly', 30, '2026-12-16'::timestamptz),
  ('GR-02', 'Grinding Motors servicing', 'Imported from Maintenance Tracker — ZXM-1 / Half Yearly', 182, '2027-03-29'::timestamptz),
  ('GR-01', 'Sliding Block Lubrication', 'Imported from Maintenance Tracker — Hiesng Machine / Daily', 1, '2026-11-30'::timestamptz),
  ('GR-01', 'Turn Table Bearing block greasing', 'Imported from Maintenance Tracker — Hiesng Machine / Monthly', 30, '2026-11-30'::timestamptz),
  ('GR-01', 'Sliding block Inspection and cleaning', 'Imported from Maintenance Tracker — Hiesng Machine / Monthly', 30, '2026-11-30'::timestamptz),
  ('GR-01', 'All Motors servicing and Seal change', 'Imported from Maintenance Tracker — Hiesng Machine / Quarterly', 91, '2026-12-14'::timestamptz),
  ('GR-01', 'Gearbox oil level check', 'Imported from Maintenance Tracker — Hiesng Machine / Monthly', 30, '2026-11-30'::timestamptz),
  ('GR-01', 'Water pump impeller and bearing change', 'Imported from Maintenance Tracker — Hiesng Machine / Yearly', 365, '2026-11-30'::timestamptz),
  ('TG-01', 'Ceramic Roller polishing', 'Imported from Maintenance Tracker — Tempering / Quarterly', 91, '2026-12-06'::timestamptz),
  ('TG-02', 'Ceramic Roller polishing', 'Imported from Maintenance Tracker — Tempering / Quarterly', 91, '2026-12-06'::timestamptz),
  ('TG-01', 'Glass Debris cleaning', 'Imported from Maintenance Tracker — Tempering / Quarterly', 91, '2026-12-06'::timestamptz),
  ('TG-02', 'Glass Debris cleaning', 'Imported from Maintenance Tracker — Tempering / Quarterly', 91, '2026-12-06'::timestamptz),
  ('TG-01', 'Blower greasing', 'Imported from Maintenance Tracker — Tempering / Quarterly', 91, '2027-01-11'::timestamptz),
  ('TG-02', 'Blower greasing', 'Imported from Maintenance Tracker — Tempering / Quarterly', 91, '2027-01-11'::timestamptz),
  ('TG-01', 'Gearbox oil level check', 'Imported from Maintenance Tracker — Tempering / Monthly', 30, '2026-12-06'::timestamptz),
  ('TG-02', 'Gearbox oil level check', 'Imported from Maintenance Tracker — Tempering / Monthly', 30, '2026-12-06'::timestamptz),
  ('TG-01', 'Oiling of moving joints', 'Imported from Maintenance Tracker — Tempering / Monthly', 30, '2026-12-06'::timestamptz),
  ('TG-02', 'Oiling of moving joints', 'Imported from Maintenance Tracker — Tempering / Monthly', 30, '2026-12-06'::timestamptz),
  ('TG-01', 'Penumatiic pipe changing', 'Imported from Maintenance Tracker — Tempering / Yearly', 365, '2026-11-30'::timestamptz),
  ('TG-02', 'Penumatiic pipe changing', 'Imported from Maintenance Tracker — Tempering / Yearly', 365, '2026-11-30'::timestamptz),
  ('TG-01', 'Backup UPS batteries inspection', 'Imported from Maintenance Tracker — Tempering / Yearly', 365, '2026-11-30'::timestamptz),
  ('TG-02', 'Backup UPS batteries inspection', 'Imported from Maintenance Tracker — Tempering / Yearly', 365, '2026-11-30'::timestamptz),
  ('TG-01', 'UPS backup  time testing', 'Imported from Maintenance Tracker — Tempering / Yearly', 365, '2026-11-30'::timestamptz),
  ('TG-02', 'UPS backup  time testing', 'Imported from Maintenance Tracker — Tempering / Yearly', 365, '2026-11-30'::timestamptz),
  ('COMP-GA30', 'Every 2000 hrs maintenance starting hours 1703 (next PM at 3703)', 'Imported from Maintenance Tracker — Compressor GA-30 / Yearly', 365, '2027-05-21'::timestamptz),
  ('COMP-GA30', 'Air filter cleaning', 'Imported from Maintenance Tracker — Compressor GA-30 / Weekly', 7, '2026-11-30'::timestamptz),
  ('COMP-GA30', 'oil Level check', 'Imported from Maintenance Tracker — Compressor GA-30 / Daily', 1, '2026-11-30'::timestamptz),
  ('COMP-GA30', 'Compressor cleaning', 'Imported from Maintenance Tracker — Compressor GA-30 / Weekly', 7, '2026-11-30'::timestamptz),
  ('COMP-GA15', 'Air filter cleaning', 'Imported from Maintenance Tracker — Compressor GA-15 / Weekly', 7, '2026-11-30'::timestamptz),
  ('COMP-GA15', 'oil Level check', 'Imported from Maintenance Tracker — Compressor GA-15 / Daily', 1, '2026-11-30'::timestamptz),
  ('COMP-GA15', 'Compressor cleaning', 'Imported from Maintenance Tracker — Compressor GA-15 / Weekly', 7, '2026-11-30'::timestamptz),
  ('COMP-GA15', 'Every 2000 hrs maintenance starting hours 8,835 (next PM at 10,835)', 'Imported from Maintenance Tracker — Compressor GA-15 / Yearly', 365, '2027-10-20'::timestamptz),
  ('COMP-GA15', 'Every 4000 hrs maintenance starting hours 8,835 (next PM at 12,835)', 'Imported from Maintenance Tracker — Compressor GA-15 / Yearly', 365, '2027-10-20'::timestamptz),
  ('COMP-GA75', 'Air filter cleaning', 'Imported from Maintenance Tracker — Compressor GA-75 / Weekly', 7, '2026-11-30'::timestamptz),
  ('COMP-GA75', 'oil Level check', 'Imported from Maintenance Tracker — Compressor GA-75 / Daily', 1, '2026-11-30'::timestamptz),
  ('COMP-GA75', 'Compressor cleaning', 'Imported from Maintenance Tracker — Compressor GA-75 / Weekly', 7, '2026-11-30'::timestamptz),
  ('ELE-TRANS1', 'yearly dehydration of transformer', 'Imported from Maintenance Tracker — Transformer / Yearly', 365, '2027-02-13'::timestamptz),
  ('ELE-TRANS1', 'yearly oil check of transformer', 'Imported from Maintenance Tracker — Transformer / Yearly', 365, '2027-02-13'::timestamptz),
  ('ELE-TRANS1', 'dehydration date 13-02-2026', 'Imported from Maintenance Tracker — Transformer / Yearly', 365, '2027-02-13'::timestamptz),
  ('GEN-BACKUP', 'Preventive maintenance (oil change, oil filter, fuel filter and air filter)', 'Imported from Maintenance Tracker — Backup generator / Yearly', 365, '2027-03-14'::timestamptz),
  ('GEN-OFFICE', 'oil change date', 'Imported from Maintenance Tracker — Office generator / Yearly', 365, '2027-08-13'::timestamptz),
  ('GEN-CAT', 'Preventive maintenance (oil change, oil filter, fuel filter and air filter)', 'Imported from Maintenance Tracker — Caterpillar generator / Yearly', 365, '2027-11-11'::timestamptz),
  ('ELE-LTROOM', 'Cleaning of panels', 'Imported from Maintenance Tracker — L.T Room / Weekly', 7, '2026-12-05'::timestamptz),
  ('ELE-LTROOM', 'Battery voltage check', 'Imported from Maintenance Tracker — L.T Room / Weekly', 7, '2026-12-05'::timestamptz),
  ('UTIL-ENGPUMP', 'Cleaning of pump and startup', 'Imported from Maintenance Tracker — Engine pump / Monthly', 30, '2026-12-07'::timestamptz),
  ('UTIL-ENGPUMP', 'Oil change', 'Imported from Maintenance Tracker — Engine pump / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('CRANE-5T', 'guide rail cleaning', 'Imported from Maintenance Tracker — Hoist crane 5 ton / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('CRANE-5T', 'lubrication and gearbox oil check', 'Imported from Maintenance Tracker — Hoist crane 5 ton / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('CRANE-10T', 'guide rail cleaning', 'Imported from Maintenance Tracker — Hoist crane 10 ton / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('CRANE-10T', 'lubrication and gearbox oil check', 'Imported from Maintenance Tracker — Hoist crane 10 ton / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('CRANE-QC', 'guide rail cleaning', 'Imported from Maintenance Tracker — Hoist crane at Q/C  gate / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('CRANE-QC', 'lubrication and gearbox oil check', 'Imported from Maintenance Tracker — Hoist crane at Q/C  gate / Half Yearly', 182, '2026-11-30'::timestamptz),
  ('HVAC-AC1', 'cleaning', 'Imported from Maintenance Tracker — Air conditioning units / Monthly', 30, '2026-12-22'::timestamptz),
  ('ELE-UPS1', 'Batteries volts and backup testinng', 'Imported from Maintenance Tracker — UPS (bending, cutting, tempering and aluminium / Half Yearly', 182, '2027-05-08'::timestamptz)
) as v(asset_code, name, description, interval_days, next_due_at)
join public.assets a on a.asset_code = v.asset_code
where not exists (
  select 1 from public.pm_plans p
  where p.asset_id = a.id and p.name = v.name
);

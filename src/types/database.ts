// Hand-written for v1. Replace with Supabase-generated types later via:
//   npx supabase gen types typescript --project-id hrtkrkhcizkqivnldzfj > src/types/database.ts

export type UserRole =
  | 'super_admin'
  | 'management'
  | 'maintenance_manager'
  | 'maintenance_supervisor'
  | 'mechanical_technician'
  | 'electrical_technician'
  | 'utility_technician'
  | 'storekeeper'
  | 'production_manager'
  | 'machine_operator'

export type AssetStatus = 'operational' | 'down' | 'under_maintenance' | 'decommissioned'
export type AssetCriticality = 'low' | 'medium' | 'high' | 'critical'

export type WorkOrderType = 'corrective' | 'emergency' | 'preventive' | 'inspection'
export type WorkOrderStatus = 'open' | 'assigned' | 'in_progress' | 'on_hold' | 'completed' | 'closed' | 'cancelled'
export type WorkOrderPriority = 'low' | 'medium' | 'high' | 'critical'

export interface Profile {
  id: string
  full_name: string
  role: UserRole
  department: string | null
  phone: string | null
  is_active: boolean
}

export interface Asset {
  id: string
  parent_id: string | null
  asset_code: string
  name: string
  category: string | null
  manufacturer: string | null
  model: string | null
  serial_number: string | null
  location_id: string | null
  department: string | null
  production_line: string | null
  installation_date: string | null
  status: AssetStatus
  criticality: AssetCriticality
  created_at: string
}

export interface WorkOrder {
  id: string
  wo_number: string
  asset_id: string
  work_type: WorkOrderType
  status: WorkOrderStatus
  priority: WorkOrderPriority
  title: string
  description: string | null
  reported_by: string | null
  assigned_to: string | null
  failure_at: string | null
  detected_at: string | null
  acknowledged_at: string | null
  arrived_at: string | null
  repair_started_at: string | null
  repair_completed_at: string | null
  verified_at: string | null
  production_restart_at: string | null
  closed_at: string | null
  total_cost: number
  created_at: string
}

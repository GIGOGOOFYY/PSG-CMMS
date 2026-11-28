import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabaseClient'
import type { WorkOrder } from '../types/database'

export default function WorkOrders() {
  const [orders, setOrders] = useState<WorkOrder[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    supabase
      .from('work_orders')
      .select('*')
      .order('created_at', { ascending: false })
      .then(({ data }) => {
        setOrders((data as WorkOrder[]) ?? [])
        setLoading(false)
      })
  }, [])

  return (
    <div style={{ padding: 24 }}>
      <h1>Work Orders</h1>
      {loading ? (
        <p>Loading…</p>
      ) : orders.length === 0 ? (
        <p style={{ color: '#999' }}>No work orders yet.</p>
      ) : (
        <table cellPadding={8} style={{ borderCollapse: 'collapse', width: '100%' }}>
          <thead>
            <tr style={{ textAlign: 'left', borderBottom: '1px solid #ddd' }}>
              <th>WO #</th>
              <th>Title</th>
              <th>Type</th>
              <th>Status</th>
              <th>Priority</th>
            </tr>
          </thead>
          <tbody>
            {orders.map((wo) => (
              <tr key={wo.id} style={{ borderBottom: '1px solid #eee' }}>
                <td>{wo.wo_number}</td>
                <td>{wo.title}</td>
                <td>{wo.work_type}</td>
                <td>{wo.status}</td>
                <td>{wo.priority}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  )
}

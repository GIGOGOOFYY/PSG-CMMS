import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabaseClient'

interface AssetReliabilityRow {
  asset_id: string
  asset_code: string
  asset_name: string
  failure_count: number | null
  mttr_hours: number | null
  total_downtime_hours: number | null
}

export default function Dashboard() {
  const [rows, setRows] = useState<AssetReliabilityRow[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    supabase
      .from('v_asset_reliability')
      .select('*')
      .order('total_downtime_hours', { ascending: false })
      .limit(20)
      .then(({ data }) => {
        setRows((data as AssetReliabilityRow[]) ?? [])
        setLoading(false)
      })
  }, [])

  return (
    <div style={{ padding: 24 }}>
      <h1>Reliability Dashboard</h1>
      <p style={{ color: '#666' }}>
        Pulled directly from the <code>v_asset_reliability</code> view — no KPI math in the frontend.
      </p>
      {loading ? (
        <p>Loading…</p>
      ) : (
        <table cellPadding={8} style={{ borderCollapse: 'collapse', width: '100%', marginTop: 16 }}>
          <thead>
            <tr style={{ textAlign: 'left', borderBottom: '1px solid #ddd' }}>
              <th>Asset</th>
              <th>Failures</th>
              <th>MTTR (hrs)</th>
              <th>Total Downtime (hrs)</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.asset_id} style={{ borderBottom: '1px solid #eee' }}>
                <td>{r.asset_name} <span style={{ color: '#999' }}>({r.asset_code})</span></td>
                <td>{r.failure_count ?? 0}</td>
                <td>{r.mttr_hours ? r.mttr_hours.toFixed(1) : '—'}</td>
                <td>{r.total_downtime_hours ? r.total_downtime_hours.toFixed(1) : '—'}</td>
              </tr>
            ))}
            {rows.length === 0 && (
              <tr>
                <td colSpan={4} style={{ color: '#999' }}>
                  No assets yet — add some in the Assets page to see reliability data here.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      )}
    </div>
  )
}

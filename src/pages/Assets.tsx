import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabaseClient'
import type { Asset } from '../types/database'

export default function Assets() {
  const [assets, setAssets] = useState<Asset[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    supabase
      .from('assets')
      .select('*')
      .order('created_at', { ascending: false })
      .then(({ data }) => {
        setAssets((data as Asset[]) ?? [])
        setLoading(false)
      })
  }, [])

  return (
    <div style={{ padding: 24 }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <h1>Assets</h1>
        <Link to="/assets/new"><button>+ Add Asset</button></Link>
      </div>
      {loading ? (
        <p>Loading…</p>
      ) : assets.length === 0 ? (
        <p style={{ color: '#999' }}>No assets registered yet.</p>
      ) : (
        <table cellPadding={8} style={{ borderCollapse: 'collapse', width: '100%' }}>
          <thead>
            <tr style={{ textAlign: 'left', borderBottom: '1px solid #ddd' }}>
              <th>Code</th>
              <th>Name</th>
              <th>Category</th>
              <th>Status</th>
              <th>Criticality</th>
            </tr>
          </thead>
          <tbody>
            {assets.map((a) => (
              <tr key={a.id} style={{ borderBottom: '1px solid #eee' }}>
                <td>{a.asset_code}</td>
                <td>{a.name}</td>
                <td>{a.category ?? '—'}</td>
                <td>{a.status}</td>
                <td>{a.criticality}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  )
}

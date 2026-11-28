import { useEffect, useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabaseClient'
import { useAuth } from '../context/AuthContext'
import type { Asset, WorkOrderPriority } from '../types/database'

const inputStyle: React.CSSProperties = { padding: 8, border: '1px solid #ccc', borderRadius: 4 }
const labelStyle: React.CSSProperties = { display: 'flex', flexDirection: 'column', gap: 4, fontSize: 13 }

// Priority drives which work-order "type" this becomes — matches the
// vision doc's emergency vs. routine-corrective distinction without
// asking the reporting operator to classify it themselves.
function workTypeForPriority(priority: WorkOrderPriority) {
  return priority === 'critical' || priority === 'high' ? 'emergency' : 'corrective'
}

export default function ReportBreakdown() {
  const navigate = useNavigate()
  const { session } = useAuth()
  const [assets, setAssets] = useState<Asset[]>([])
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const [assetId, setAssetId] = useState('')
  const [title, setTitle] = useState('')
  const [description, setDescription] = useState('')
  const [priority, setPriority] = useState<WorkOrderPriority>('medium')
  const [failureAt, setFailureAt] = useState(() => new Date().toISOString().slice(0, 16))

  useEffect(() => {
    supabase
      .from('assets')
      .select('*')
      .order('name')
      .then(({ data }) => setAssets((data as Asset[]) ?? []))
  }, [])

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!assetId) {
      setError('Select which asset broke down.')
      return
    }
    setSaving(true)
    setError(null)

    const now = new Date().toISOString()
    const { error } = await supabase.from('work_orders').insert({
      asset_id: assetId,
      work_type: workTypeForPriority(priority),
      origin: 'breakdown_report',
      status: 'open',
      priority,
      title,
      description: description || null,
      reported_by: session?.user.id ?? null,
      failure_at: new Date(failureAt).toISOString(),
      detected_at: now, // reporting it now IS the detection event for v1
    })

    if (error) {
      setError(error.message)
      setSaving(false)
      return
    }
    navigate('/work-orders')
  }

  return (
    <div style={{ padding: 24, maxWidth: 560 }}>
      <h1>Report Breakdown</h1>
      <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <label style={labelStyle}>
          Asset *
          <select style={inputStyle} value={assetId} onChange={(e) => setAssetId(e.target.value)} required>
            <option value="">— Select asset —</option>
            {assets.map((a) => (
              <option key={a.id} value={a.id}>{a.name} ({a.asset_code})</option>
            ))}
          </select>
          {assets.length === 0 && (
            <span style={{ color: '#999' }}>No assets registered yet — add one first.</span>
          )}
        </label>
        <label style={labelStyle}>
          What happened? *
          <input style={inputStyle} value={title} onChange={(e) => setTitle(e.target.value)} required placeholder="e.g. Furnace stopped mid-cycle" />
        </label>
        <label style={labelStyle}>
          Details
          <textarea style={{ ...inputStyle, minHeight: 80 }} value={description} onChange={(e) => setDescription(e.target.value)} />
        </label>
        <div style={{ display: 'flex', gap: 12 }}>
          <label style={{ ...labelStyle, flex: 1 }}>
            Priority
            <select style={inputStyle} value={priority} onChange={(e) => setPriority(e.target.value as WorkOrderPriority)}>
              <option value="low">Low</option>
              <option value="medium">Medium</option>
              <option value="high">High</option>
              <option value="critical">Critical</option>
            </select>
          </label>
          <label style={{ ...labelStyle, flex: 1 }}>
            When did it fail? *
            <input
              style={inputStyle}
              type="datetime-local"
              value={failureAt}
              onChange={(e) => setFailureAt(e.target.value)}
              required
            />
          </label>
        </div>
        {error && <p style={{ color: 'crimson', fontSize: 13 }}>{error}</p>}
        <div style={{ display: 'flex', gap: 8 }}>
          <button type="submit" disabled={saving}>{saving ? 'Submitting…' : 'Report Breakdown'}</button>
          <button type="button" onClick={() => navigate('/work-orders')}>Cancel</button>
        </div>
      </form>
    </div>
  )
}

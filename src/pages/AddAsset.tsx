import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabaseClient'
import type { AssetCriticality, AssetStatus } from '../types/database'

const inputStyle: React.CSSProperties = { padding: 8, border: '1px solid #ccc', borderRadius: 4 }
const labelStyle: React.CSSProperties = { display: 'flex', flexDirection: 'column', gap: 4, fontSize: 13 }

export default function AddAsset() {
  const navigate = useNavigate()
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const [assetCode, setAssetCode] = useState('')
  const [name, setName] = useState('')
  const [category, setCategory] = useState('')
  const [manufacturer, setManufacturer] = useState('')
  const [model, setModel] = useState('')
  const [department, setDepartment] = useState('')
  const [productionLine, setProductionLine] = useState('')
  const [criticality, setCriticality] = useState<AssetCriticality>('medium')
  const [status, setStatus] = useState<AssetStatus>('operational')

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setSaving(true)
    setError(null)

    const { error } = await supabase.from('assets').insert({
      asset_code: assetCode,
      name,
      category: category || null,
      manufacturer: manufacturer || null,
      model: model || null,
      department: department || null,
      production_line: productionLine || null,
      criticality,
      status,
    })

    if (error) {
      setError(error.message)
      setSaving(false)
      return
    }
    navigate('/assets')
  }

  return (
    <div style={{ padding: 24, maxWidth: 560 }}>
      <h1>Add Asset</h1>
      <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <label style={labelStyle}>
          Asset Code *
          <input style={inputStyle} value={assetCode} onChange={(e) => setAssetCode(e.target.value)} required placeholder="e.g. FUR-02" />
        </label>
        <label style={labelStyle}>
          Name *
          <input style={inputStyle} value={name} onChange={(e) => setName(e.target.value)} required placeholder="e.g. Tempering Furnace 2" />
        </label>
        <label style={labelStyle}>
          Category
          <input style={inputStyle} value={category} onChange={(e) => setCategory(e.target.value)} placeholder="e.g. Tempering Furnace" />
        </label>
        <div style={{ display: 'flex', gap: 12 }}>
          <label style={{ ...labelStyle, flex: 1 }}>
            Manufacturer
            <input style={inputStyle} value={manufacturer} onChange={(e) => setManufacturer(e.target.value)} />
          </label>
          <label style={{ ...labelStyle, flex: 1 }}>
            Model
            <input style={inputStyle} value={model} onChange={(e) => setModel(e.target.value)} />
          </label>
        </div>
        <div style={{ display: 'flex', gap: 12 }}>
          <label style={{ ...labelStyle, flex: 1 }}>
            Department
            <input style={inputStyle} value={department} onChange={(e) => setDepartment(e.target.value)} />
          </label>
          <label style={{ ...labelStyle, flex: 1 }}>
            Production Line
            <input style={inputStyle} value={productionLine} onChange={(e) => setProductionLine(e.target.value)} />
          </label>
        </div>
        <div style={{ display: 'flex', gap: 12 }}>
          <label style={{ ...labelStyle, flex: 1 }}>
            Criticality
            <select style={inputStyle} value={criticality} onChange={(e) => setCriticality(e.target.value as AssetCriticality)}>
              <option value="low">Low</option>
              <option value="medium">Medium</option>
              <option value="high">High</option>
              <option value="critical">Critical</option>
            </select>
          </label>
          <label style={{ ...labelStyle, flex: 1 }}>
            Status
            <select style={inputStyle} value={status} onChange={(e) => setStatus(e.target.value as AssetStatus)}>
              <option value="operational">Operational</option>
              <option value="down">Down</option>
              <option value="under_maintenance">Under Maintenance</option>
              <option value="decommissioned">Decommissioned</option>
            </select>
          </label>
        </div>
        {error && <p style={{ color: 'crimson', fontSize: 13 }}>{error}</p>}
        <div style={{ display: 'flex', gap: 8 }}>
          <button type="submit" disabled={saving}>{saving ? 'Saving…' : 'Save Asset'}</button>
          <button type="button" onClick={() => navigate('/assets')}>Cancel</button>
        </div>
      </form>
    </div>
  )
}

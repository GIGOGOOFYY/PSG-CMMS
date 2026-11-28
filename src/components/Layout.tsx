import { NavLink, Outlet } from 'react-router-dom'
import { useAuth } from '../context/AuthContext'

export default function Layout() {
  const { profile, signOut } = useAuth()

  const linkStyle = ({ isActive }: { isActive: boolean }) => ({
    display: 'block',
    padding: '8px 16px',
    color: isActive ? '#fff' : '#ccc',
    background: isActive ? '#2563eb' : 'transparent',
    borderRadius: 6,
    textDecoration: 'none',
  })

  return (
    <div style={{ display: 'flex', minHeight: '100vh' }}>
      <nav style={{ width: 220, background: '#111827', padding: 16, display: 'flex', flexDirection: 'column', gap: 4 }}>
        <div style={{ color: '#fff', fontWeight: 600, marginBottom: 16 }}>PSG-CMMS</div>
        <NavLink to="/" style={linkStyle} end>Dashboard</NavLink>
        <NavLink to="/assets" style={linkStyle}>Assets</NavLink>
        <NavLink to="/work-orders" style={linkStyle}>Work Orders</NavLink>
        <div style={{ marginTop: 'auto', color: '#9ca3af', fontSize: 13 }}>
          {profile?.full_name ?? 'Loading…'} <br />
          <span style={{ fontSize: 11 }}>{profile?.role}</span>
          <button onClick={signOut} style={{ marginTop: 8, width: '100%' }}>Sign out</button>
        </div>
      </nav>
      <main style={{ flex: 1, background: '#f9fafb' }}>
        <Outlet />
      </main>
    </div>
  )
}

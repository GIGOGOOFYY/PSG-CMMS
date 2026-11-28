import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom'
import { AuthProvider, useAuth } from './context/AuthContext'
import Layout from './components/Layout'
import Login from './pages/Login'
import Dashboard from './pages/Dashboard'
import Assets from './pages/Assets'
import AddAsset from './pages/AddAsset'
import WorkOrders from './pages/WorkOrders'
import ReportBreakdown from './pages/ReportBreakdown'

function ProtectedRoutes() {
  const { session, loading } = useAuth()
  if (loading) return <p style={{ padding: 24 }}>Loading…</p>
  if (!session) return <Navigate to="/login" replace />
  return <Layout />
}

export default function App() {
  return (
    <BrowserRouter>
      <AuthProvider>
        <Routes>
          <Route path="/login" element={<Login />} />
          <Route element={<ProtectedRoutes />}>
            <Route path="/" element={<Dashboard />} />
            <Route path="/assets" element={<Assets />} />
            <Route path="/assets/new" element={<AddAsset />} />
            <Route path="/work-orders" element={<WorkOrders />} />
            <Route path="/work-orders/new" element={<ReportBreakdown />} />
          </Route>
        </Routes>
      </AuthProvider>
    </BrowserRouter>
  )
}

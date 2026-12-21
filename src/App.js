import React from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import MainLayout from './components/Layout/MainLayout';
import ActivityLogs from './pages/ActivityLogs';
import Alerts from './pages/Alerts';
import Bookings from './pages/Bookings';
import Dashboard from './pages/Dashboard';
import Drivers from './pages/Drivers';
import Geofences from './pages/Geofences';
import Login from './pages/Login';
import ManageFleets from './pages/ManageFleets';
import Messages from './pages/Messages';
import Reports from './pages/Reports';
import Staff from './pages/Staff';
import { AuthProvider, useAuth } from './context/AuthContext';
import { SosDemoProvider } from './context/SosDemoContext';

function AppContent() {
  const { isAuthenticated, isLoading } = useAuth();

  if (isLoading) {
    return (
      <main className="auth-loading" role="status" aria-live="polite">
        Checking your SGT account…
      </main>
    );
  }
  if (!isAuthenticated) return <Login />;

  return (
    <SosDemoProvider><Routes>
      <Route path="/" element={<MainLayout />}>
        <Route index element={<Dashboard />} />
        <Route path="vehicles" element={<ManageFleets />} />
        <Route path="bookings" element={<Bookings />} />
        <Route path="messages" element={<Messages />} />
        <Route path="drivers" element={<Drivers />} />
        <Route path="geofences" element={<Geofences />} />
        <Route path="reports" element={<Reports />} />
        <Route path="staff" element={<Staff />} />
        <Route path="notifications" element={<Alerts />} />
        <Route path="logs" element={<ActivityLogs />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Route>
    </Routes></SosDemoProvider>
  );
}

function App() {
  return (
    <AuthProvider>
      <BrowserRouter>
        <AppContent />
      </BrowserRouter>
    </AuthProvider>
  );
}

export default App;

import React, { useEffect, useState } from 'react';
import { Outlet } from 'react-router-dom';
import { useFleetSnapshot } from '../../hooks/useFleetSnapshot';
import Navbar from '../Navbar/Navbar';
import Sidebar from '../Sidebar/Sidebar';
import './MainLayout.css';

export default function MainLayout() {
  const [sidebarExpanded, setSidebarExpanded] = useState(true);
  const [demoGeofenceCount, setDemoGeofenceCount] = useState(0);
  const snapshot = useFleetSnapshot();
  useEffect(() => {
    const update = event => setDemoGeofenceCount(Number.isFinite(event.detail?.count) ? event.detail.count : 0);
    window.addEventListener('gfleet-demo-geofence-count', update);
    return () => window.removeEventListener('gfleet-demo-geofence-count', update);
  }, []);
  const alertCount = (snapshot.alerts?.filter(alert => !alert.acknowledged).length || 0) + demoGeofenceCount;
  return <div className={`app-shell${sidebarExpanded ? ' app-shell--sidebar-expanded' : ''}`}>
    <Sidebar alertCount={alertCount}/>
    <div className="main-content">
      <Navbar onMenuClick={() => setSidebarExpanded(value => !value)} sidebarExpanded={sidebarExpanded}/>
      <main className="app-content"><Outlet context={snapshot}/></main>
    </div>
    {sidebarExpanded && <button type="button" className="sidebar-scrim" aria-label="Close navigation" onClick={() => setSidebarExpanded(false)}/>}
  </div>;
}

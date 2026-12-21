import React from 'react';
import { NavLink } from 'react-router-dom';
import { useAuth } from '../../context/AuthContext';
import './Sidebar.css';

const items = [
  { label: 'Fleet Tracking', to: '/', icon: <><path d="M3 6h18v13H3z"/><path d="M7 19v2m10-2v2M7 10h.01M17 10h.01M6 16h12"/></> },
  { label: 'Vehicles', to: '/vehicles', icon: <><path d="m3 14 2-6a2 2 0 0 1 2-1.4h10A2 2 0 0 1 19 8l2 6v5h-2v-2H5v2H3z"/><path d="M5 13h14M6.5 16h.01M17.5 16h.01"/></> },
  { label: 'Bookings', to: '/bookings', icon: <><rect x="3" y="4" width="18" height="17" rx="2"/><path d="M16 2v4M8 2v4M3 9h18M8 13h3m-3 4h7"/></> },
  { label: 'Messages', to: '/messages', icon: <><path d="M21 11.5a8.5 8.5 0 0 1-12.4 7.6L3 21l1.9-5.6A8.5 8.5 0 1 1 21 11.5Z"/><path d="M8 11h.01M12 11h.01M16 11h.01"/></> },
  { label: 'Geofences', to: '/geofences', icon: <><path d="M12 22s8-7 8-12a8 8 0 1 0-16 0c0 5 8 12 8 12Z"/><circle cx="12" cy="10" r="3"/></> },
  { label: 'Trips & Reports', to: '/reports', icon: <><path d="M4 20h16M6 17V9m4 8V4m4 13v-6m4 6V7"/></> },
  { label: 'Alerts', to: '/notifications', icon: <><path d="M18 9a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9ZM10 21h4"/></> },
];

export default function Sidebar({ alertCount }) {
  const { logout } = useAuth();
  return <aside className="sidebar" aria-label="Main navigation">
    <div className="sidebar-brand-block">
      <span className="sidebar-brand-kicker">◉ G-FLEET</span>
      <div className="sidebar-wordmark"><strong>SGT CAR</strong> <em>RENTALS</em></div>
      <span className="sidebar-welcome">Welcome Back Admin</span>
    </div>
    <nav className="sidebar-navigation" id="main-navigation"><ul className="sidebar-nav">
      {items.map(item => <li key={item.to}><NavLink to={item.to} end={item.to === '/'} className={({ isActive }) => `sidebar-link${isActive ? ' sidebar-link--active' : ''}`}>
        <svg viewBox="0 0 24 24" aria-hidden="true">{item.icon}</svg><span>{item.label}</span>{item.label === 'Alerts' && alertCount > 0 && <b className="sidebar-alert-count">{alertCount > 99 ? '99+' : alertCount}</b>}
      </NavLink></li>)}
      <li><span className="sidebar-link sidebar-link--disabled" aria-disabled="true" title="Maintenance tools are coming soon"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14 7a5 5 0 0 0-6 6L3 18l3 3 5-5a5 5 0 0 0 6-6l-3 3-3-3z"/></svg><span>Maintenance</span></span></li>
    </ul></nav>
    <div className="sidebar-footer"><button type="button" className="sidebar-link sidebar-settings" disabled title="Settings are not available yet"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="3"/><path d="m19.4 15 .1.1a1.8 1.8 0 0 1-2.5 2.5l-.1-.1a1.8 1.8 0 0 0-3.1 1.3v.2a1.8 1.8 0 0 1-3.6 0v-.2a1.8 1.8 0 0 0-3.1-1.3l-.1.1a1.8 1.8 0 0 1-2.5-2.5l.1-.1a1.8 1.8 0 0 0-1.3-3.1h-.2a1.8 1.8 0 0 1 0-3.6h.2a1.8 1.8 0 0 0 1.3-3.1l-.1-.1a1.8 1.8 0 0 1 2.5-2.5l.1.1a1.8 1.8 0 0 0 3.1-1.3v-.2a1.8 1.8 0 0 1 3.6 0v.2a1.8 1.8 0 0 0 3.1 1.3l.1-.1a1.8 1.8 0 0 1 2.5 2.5l-.1.1a1.8 1.8 0 0 0 1.3 3.1h.2a1.8 1.8 0 0 1 0 3.6h-.2a1.8 1.8 0 0 0-1.3 3.1Z"/></svg><span>Settings</span></button>
      <button type="button" className="sidebar-link sidebar-logout" onClick={logout}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 17l5-5-5-5M15 12H3M12 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-6"/></svg><span>Log Out</span></button>
    </div>
  </aside>;
}

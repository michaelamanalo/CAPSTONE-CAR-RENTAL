import React from 'react';
import { isDemoMode } from '../../services/demoMode';
import './Navbar.css';

export default function Navbar({ onMenuClick, sidebarExpanded }) {
  return <header className="navbar">
    <button type="button" className="navbar-menu" onClick={onMenuClick} aria-label={sidebarExpanded ? 'Collapse navigation' : 'Open navigation'} aria-expanded={sidebarExpanded} aria-controls="main-navigation"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6h16M4 12h16M4 18h16"/></svg></button>
    <strong className="navbar-title">SGT - Live Map</strong>
    <div className="navbar-actions">{isDemoMode && <span className="navbar-demo">DEMO DATA</span>}<span className="navbar-avatar" role="img" aria-label="Admin account"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></svg></span></div>
  </header>;
}

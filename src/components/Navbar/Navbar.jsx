import React from 'react';
import { Link } from 'react-router-dom';
import { isDemoMode } from '../../services/demoMode';
import { useSosDemo } from '../../context/SosDemoContext';
import './Navbar.css';

export default function Navbar({ onMenuClick, sidebarExpanded }) {
  const sos = useSosDemo();
  return <header className="navbar">
    <button type="button" className="navbar-menu" onClick={onMenuClick} aria-label={sidebarExpanded ? 'Collapse navigation' : 'Open navigation'} aria-expanded={sidebarExpanded} aria-controls="main-navigation"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6h16M4 12h16M4 18h16"/></svg></button>
    <strong className="navbar-title">SGT - Live Map</strong>
    <div className="navbar-actions">{sos.enabled && sos.latestAlert && <Link className="navbar-sos" to="/notifications" aria-label={'Demo SOS emergency ' + (sos.latestAlert.acknowledged ? 'acknowledged' : 'needs attention')}><span aria-hidden="true">!</span><strong>Demo SOS</strong>{!sos.latestAlert.acknowledged && <i aria-hidden="true"/>}</Link>}{isDemoMode && <span className="navbar-demo">DEMO DATA</span>}<span className="navbar-avatar" role="img" aria-label="Admin account"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></svg></span></div>
  </header>;
}

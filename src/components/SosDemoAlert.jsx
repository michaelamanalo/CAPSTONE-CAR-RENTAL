import React from 'react';
import { useSosDemo } from '../context/SosDemoContext';
import './SosDemoAlert.css';

function reportedTime(value) {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? 'Time unavailable' : new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Manila' }).format(date);
}

export default function SosDemoAlert() {
  const sos = useSosDemo();
  if (!sos.enabled) return null;
  const alert = sos.latestAlert;
  const location = alert && Number.isFinite(alert.latitude) && Number.isFinite(alert.longitude)
    ? `${alert.latitude.toFixed(5)}, ${alert.longitude.toFixed(5)}` : 'Location unavailable in this preview';
  const mapUrl = alert ? `https://www.openstreetmap.org/?mlat=${alert.latitude}&mlon=${alert.longitude}#map=16/${alert.latitude}/${alert.longitude}` : '';

  return <section className="sos-demo-panel" aria-label="Demo SOS emergency preview" aria-live="polite">
    <header className="sos-demo-panel-heading"><div className="sos-demo-icon" aria-hidden="true">SOS</div><div><span className="sos-demo-kicker">DEMO ALERT · FICTIONAL</span><h2>SOS EMERGENCY</h2><p>Local dashboard preview only. No emergency services were contacted.</p></div></header>
    {!alert ? <div className="sos-demo-empty"><p>No demo SOS is active.</p><button type="button" onClick={sos.simulateSos}>Simulate SOS (Demo)</button></div> : <>
      <div className="sos-demo-details">
        <div><span>Alert reference</span><strong>{alert.id}</strong></div>
        <div><span>Customer</span><strong>{alert.customerName} · Fictional</strong></div>
        <div><span>Booking</span><strong>{alert.bookingId}</strong></div>
        <div><span>Vehicle</span><strong>{alert.vehicleLabel}</strong></div>
        <div><span>Reported</span><strong>{reportedTime(alert.reportedAt)}</strong></div>
        <div><span>Location</span><strong>{location}</strong></div>
      </div>
      <p className="sos-demo-description">{alert.description}</p>
      <div className="sos-demo-actions">
        <a href={mapUrl} target="_blank" rel="noreferrer">View Location in OpenStreetMap</a>
        {!alert.acknowledged ? <button type="button" onClick={sos.acknowledgeSos}>Acknowledge Demo SOS</button> : <strong className="sos-demo-ack">Acknowledged for this preview</strong>}
        <button type="button" className="sos-demo-secondary" onClick={sos.toggleMute} aria-pressed={sos.soundMuted}>{sos.soundMuted ? 'Unmute SOS sound' : 'Mute SOS sound'}</button>
      </div>
    </>}
    <p className="sos-demo-sound-status" role="status">{sos.soundStatus}</p>
    <div className="sos-demo-controls"><button type="button" className="sos-demo-secondary" onClick={sos.enableSound}>Enable SOS Sound</button>{alert && <button type="button" className="sos-demo-secondary" onClick={sos.simulateSos}>Simulate SOS (Demo)</button>}</div>
  </section>;
}

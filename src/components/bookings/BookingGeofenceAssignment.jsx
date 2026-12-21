import React, { useEffect, useMemo, useState } from 'react';
import L from 'leaflet';
import { GeoJSON, MapContainer, TileLayer, useMap } from 'react-leaflet';
import 'leaflet/dist/leaflet.css';
import { assignBookingGeofence, getBookingGeofenceAssignment, searchBookingGeofenceBoundaries } from '../../services/api';

const OSM = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const ATTRIBUTION = '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">OpenStreetMap</a> contributors';
const DEFAULT_CENTER = [8.0, 125.0];
const NOOP = () => {};

function adminLabel(candidate) {
  if (candidate.country === 'Philippines' && candidate.administrativeLevel === '4') return 'Province';
  if (candidate.country === 'Philippines' && candidate.administrativeLevel === '6') return 'City / Municipality';
  if (candidate.country === 'Philippines' && candidate.administrativeLevel === '10') return 'Barangay';
  return candidate.administrativeLevel ? `Administrative level ${candidate.administrativeLevel}` : 'Administrative area';
}

function normalizeAssignment(value) {
  if (!value) return null;
  return {
    ...value,
    name: value.area_name || value.name,
    displayName: value.display_name || value.displayName,
    sourceProvider: value.source_provider || value.sourceProvider,
    sourceId: value.source_id || value.sourceId,
    administrativeLevel: value.administrative_level || value.administrativeLevel,
    geometry: value.boundary_snapshot || value.geometry,
    eventHistory: value.event_history || value.eventHistory || [],
  };
}

function FitBoundary({ geometry }) {
  const map = useMap();
  useEffect(() => {
    if (!geometry) return;
    const bounds = L.geoJSON({ type: 'Feature', properties: {}, geometry }).getBounds();
    if (bounds.isValid()) map.fitBounds(bounds, { padding: [24, 24], maxZoom: 11 });
  }, [geometry, map]);
  return null;
}

export default function BookingGeofenceAssignment({ booking, openInitially = false, onReadinessChange = NOOP, gpsMonitoringOperational = false }) {
  const bookingId = booking?.booking_id || booking?.id;
  const status = String(booking?.booking_status || booking?.status || '').toLowerCase();
  const canEdit = status === 'approved';
  const [assignment, setAssignment] = useState(null);
  const [loaded, setLoaded] = useState(false);
  const [panelOpen, setPanelOpen] = useState(openInitially);
  const [query, setQuery] = useState('');
  const [results, setResults] = useState([]);
  const [selected, setSelected] = useState(null);
  const [searching, setSearching] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [unavailable, setUnavailable] = useState(false);

  useEffect(() => { if (openInitially) setPanelOpen(true); }, [openInitially]);

  useEffect(() => {
    let live = true;
    setAssignment(null); setLoaded(false); setSelected(null); setResults([]); setError('');
    if (!bookingId) { setLoaded(true); onReadinessChange(false); return undefined; }
    getBookingGeofenceAssignment(bookingId).then(result => {
      if (!live) return;
      const next = result.success ? normalizeAssignment(result.data) : null;
      setAssignment(next);
      setLoaded(true);
      onReadinessChange(Boolean(next && ['ready', 'active', 'completed'].includes(String(next.assignment_status || next.status || '').toLowerCase())));
      if (!result.success) setError(result.error?.message || 'Booking geofence status is unavailable.');
    });
    return () => { live = false; };
  }, [bookingId, onReadinessChange]);

  const shown = selected || assignment;
  const geometry = shown?.geometry;
  const mapCenter = useMemo(() => {
    if (geometry?.type === 'Polygon') {
      const point = geometry.coordinates?.[0]?.[0];
      if (Array.isArray(point)) return [point[1], point[0]];
    }
    if (geometry?.type === 'MultiPolygon') {
      const point = geometry.coordinates?.[0]?.[0]?.[0];
      if (Array.isArray(point)) return [point[1], point[0]];
    }
    return DEFAULT_CENTER;
  }, [geometry]);

  async function search(event) {
    event.preventDefault();
    setSearching(true); setError(''); setResults([]); setSelected(null); setUnavailable(false);
    const response = await searchBookingGeofenceBoundaries(query.trim());
    if (response.success) {
      setResults(response.data?.results || []);
      setUnavailable(response.data?.unavailable === true);
    } else setError(response.error?.message || 'Administrative boundary search failed.');
    setSearching(false);
  }

  async function save() {
    if (!selected || !bookingId || !canEdit || saving) return;
    setSaving(true); setError('');
    const response = await assignBookingGeofence(bookingId, { candidate_id: selected.candidateId });
    if (response.success) {
      const next = normalizeAssignment(response.data) || normalizeAssignment(selected);
      setAssignment(next);
      setSelected(null); setPanelOpen(false);
      onReadinessChange(true);
    } else setError(response.error?.message || 'Booking geofence could not be saved.');
    setSaving(false);
  }

  return <section className="booking-geofence" aria-label="Booking geofence">
    <div className="booking-geofence-heading">
      <div><h3>Booking Geofence</h3><p className={assignment ? 'booking-geofence-ready' : 'booking-geofence-not-set'}>{!loaded ? 'Loading geofence status' : assignment ? 'Geofence Ready' : 'Geofence Not Set'}</p></div>
      {canEdit && <button type="button" className="booking-secondary" onClick={() => { setPanelOpen(value => !value); setError(''); }}>{assignment ? 'Change Geofence' : 'Set Geofence'}</button>}
    </div>
    {!loaded && <p role="status">Loading booking geofence…</p>}
    {assignment && <>
      <dl className="booking-geofence-fields"><div><dt>Allowed geographical area</dt><dd>{assignment.displayName || assignment.name || 'Area name unavailable'}</dd></div><div><dt>Boundary source</dt><dd>{assignment.sourceProvider || 'Unknown'} · {assignment.sourceId || 'Identifier unavailable'}</dd></div><div><dt>Assignment status</dt><dd>{assignment.assignment_status || assignment.status || 'Saved'}</dd></div></dl>
      {geometry && <div className="booking-geofence-map" role="region" aria-label="OpenStreetMap geofence boundary"><MapContainer center={mapCenter} zoom={7} className="booking-geofence-leaflet"><TileLayer url={OSM} attribution={ATTRIBUTION} maxZoom={19}/><FitBoundary geometry={geometry}/><GeoJSON data={{ type: 'Feature', properties: {}, geometry }} style={{ color: '#1f7951', weight: 3, fillColor: '#65b985', fillOpacity: 0.16 }}/></MapContainer></div>}
      {status === 'active' && <div className="booking-geofence-monitoring"><strong>{gpsMonitoringOperational ? 'GPS worker status: available' : 'Monitoring status: unavailable'}</strong><p>{gpsMonitoringOperational ? 'A recent GPS worker heartbeat is available. Vehicle location and GPS freshness are unverified for this booking until a tracker observation is received. The map shows the saved boundary.' : 'No recent ready GPS worker heartbeat is available. Current/last known vehicle location, GPS freshness, and live breach status are unavailable. The map shows the saved boundary only.'}</p></div>}
      {status === 'completed' && <p className="booking-geofence-monitoring">Rental geofence enforcement ended when this booking was returned. The saved boundary and booking history are retained.</p>}
      <div className="booking-geofence-history"><h4>Geofence event history</h4>{assignment.eventHistory.length ? <ol>{assignment.eventHistory.map((item, index) => <li key={item.event_id || item.id || index}>{item.event_type || item.type || 'Geofence event'} · {item.occurred_at || item.created_at || 'Time unavailable'}</li>)}</ol> : <p>No booking-specific geofence events are recorded.</p>}</div>
    </>}
    {canEdit && panelOpen && <form className="booking-geofence-form" onSubmit={search}>
      <label>Search administrative area<input aria-label="Search administrative area" value={query} onChange={event => setQuery(event.target.value)} placeholder="Bukidnon, Philippines" maxLength={120}/></label>
      <button type="submit" className="booking-secondary" disabled={searching || query.trim().length < 2}>{searching ? 'Searching…' : 'Search boundaries'}</button>
      {results.length > 0 && <ul className="booking-geofence-results">{results.map(candidate => <li key={`${candidate.sourceId}-${candidate.displayName}`}><button type="button" aria-pressed={selected?.sourceId === candidate.sourceId} onClick={() => setSelected(candidate)}><strong>{candidate.name}</strong><span>{adminLabel(candidate)} · {candidate.country}</span><small>{candidate.displayName}</small></button></li>)}</ul>}
      {unavailable && <p role="status">No reliable administrative boundary is available for this search.</p>}
      {selected?.geometry && <div className="booking-geofence-map booking-geofence-preview" role="region" aria-label="Selected OpenStreetMap boundary preview"><MapContainer center={mapCenter} zoom={7} className="booking-geofence-leaflet"><TileLayer url={OSM} attribution={ATTRIBUTION} maxZoom={19}/><FitBoundary geometry={selected.geometry}/><GeoJSON data={{ type: 'Feature', properties: {}, geometry: selected.geometry }} style={{ color: '#1f7951', weight: 3, fillColor: '#65b985', fillOpacity: 0.16 }}/></MapContainer></div>}
      <p className="booking-geofence-attribution">Boundary data © OpenStreetMap contributors. Search is for geofence assignment only; it does not provide navigation.</p>
      {error && <p role="alert" className="booking-error">{error}</p>}
      <button type="button" className="booking-primary" disabled={!selected?.candidateId || saving} onClick={save}>{saving ? 'Saving…' : 'Confirm and Save Geofence'}</button>
    </form>}
    {error && !panelOpen && <p role="alert" className="booking-error">{error}</p>}
  </section>;
}

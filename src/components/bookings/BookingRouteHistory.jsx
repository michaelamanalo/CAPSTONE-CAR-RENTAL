import React, { useEffect, useMemo, useState } from 'react';
import L from 'leaflet';
import { MapContainer, Marker, Polyline, TileLayer, useMap } from 'react-leaflet';
import 'leaflet/dist/leaflet.css';
import { getBookingRouteHistory } from '../../services/api';

const DEFAULT_CENTER = [14.5995, 120.9842];
const OSM = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const ATTRIBUTION = '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">OpenStreetMap</a> contributors';

function routeIcon(kind) {
  const colors = { start: '#2c9361', end: '#d88735', selected: '#d92328' };
  return L.divIcon({ className: 'booking-route-icon', html: `<span style="--route-marker:${colors[kind]}"></span>`, iconSize: [22, 22], iconAnchor: [11, 11] });
}

function FitRoute({ points }) {
  const map = useMap();
  useEffect(() => {
    if (!points.length) return;
    const bounds = L.latLngBounds(points.map(point => [point.latitude, point.longitude]));
    if (bounds.isValid()) map.fitBounds(bounds, { padding: [28, 28], maxZoom: 15 });
  }, [map, points]);
  return null;
}

function formatTime(value) {
  if (!value || !Number.isFinite(Date.parse(value))) return 'Time unavailable';
  return new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'medium', timeZone: 'Asia/Manila' }).format(new Date(value));
}

export default function BookingRouteHistory({ booking }) {
  const [open, setOpen] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [points, setPoints] = useState([]);
  const [offset, setOffset] = useState(0);
  const [hasMore, setHasMore] = useState(false);
  const [play, setPlay] = useState(false);
  const [selectedIndex, setSelectedIndex] = useState(0);
  const bookingId = booking?.booking_id;
  const status = String(booking?.booking_status || '').toLowerCase();
  const eligible = ['active', 'completed'].includes(status) && Boolean(booking?.actual_pickup_at);

  useEffect(() => {
    if (!open || !eligible || !bookingId) return undefined;
    let live = true;
    setLoading(true); setError(''); setPoints([]); setOffset(0); setHasMore(false); setSelectedIndex(0); setPlay(false);
    getBookingRouteHistory(bookingId, { limit: 500, offset: 0 }).then(result => {
      if (!live) return;
      if (result.success && Array.isArray(result.data?.points)) {
        const chronological = [...result.data.points].sort((a, b) => Date.parse(a.timestamp) - Date.parse(b.timestamp));
        setPoints(chronological); setHasMore(result.data.has_more === true);
      } else setError(result.error?.message || 'Route history could not be loaded.');
      setLoading(false);
    });
    return () => { live = false; };
  }, [open, eligible, bookingId]);

  useEffect(() => {
    if (!play || points.length < 2) return undefined;
    const timer = window.setInterval(() => setSelectedIndex(index => {
      if (index >= points.length - 1) { setPlay(false); return index; }
      return index + 1;
    }), 1000);
    return () => window.clearInterval(timer);
  }, [play, points.length]);

  const line = useMemo(() => points.map(point => [point.latitude, point.longitude]), [points]);
  const selected = points[selectedIndex];

  async function loadNextPage() {
    const nextOffset = offset + 500;
    setLoading(true); setError('');
    const result = await getBookingRouteHistory(bookingId, { limit: 500, offset: nextOffset });
    if (result.success && Array.isArray(result.data?.points)) {
      const next = [...result.data.points].sort((a, b) => Date.parse(a.timestamp) - Date.parse(b.timestamp));
      setPoints(current => [...current, ...next]); setOffset(nextOffset); setHasMore(result.data.has_more === true);
    } else setError(result.error?.message || 'More route history could not be loaded.');
    setLoading(false);
  }

  return <section className="booking-route-history" aria-label="Route history">
    <h3>Route History</h3>
    {!eligible && <p className="booking-route-empty">No route history available for this booking.</p>}
    {eligible && <>
      <button className="booking-secondary" type="button" aria-expanded={open} onClick={() => setOpen(value => !value)}>{open ? 'Hide Rental Route' : 'View Rental Route'}</button>
      {open && <div className="booking-route-content">
        {loading && <p role="status">Loading route history…</p>}
        {error && <p role="alert" className="booking-error">{error}</p>}
        {!loading && !error && points.length === 0 && <p className="booking-route-empty">No route history available for this booking.</p>}
        {points.length > 0 && <>
          <div className="booking-route-map" role="region" aria-label="OpenStreetMap rental route">
            <MapContainer center={line[0] || DEFAULT_CENTER} zoom={12} scrollWheelZoom className="booking-route-leaflet">
              <TileLayer url={OSM} attribution={ATTRIBUTION} maxZoom={19}/>
              <FitRoute points={points}/>
              <Polyline positions={line} pathOptions={{ color: '#d92328', weight: 4, opacity: 0.8 }}/>
              {points[0] && <Marker position={line[0]} icon={routeIcon('start')} title="Rental route start"/>}
              {points.length > 1 && <Marker position={line[line.length - 1]} icon={routeIcon('end')} title="Rental route end"/>}
              {selected && <Marker position={[selected.latitude, selected.longitude]} icon={routeIcon('selected')} title="Selected historical GPS point"/>}
            </MapContainer>
          </div>
          <p className="booking-route-meta">{points.length} recorded point{points.length === 1 ? '' : 's'} loaded · GPS source: Not recorded</p>
          <div className="booking-route-controls">
            <button type="button" className="booking-secondary" disabled={selectedIndex <= 0} onClick={() => setSelectedIndex(value => Math.max(0, value - 1))}>Previous point</button>
            <button type="button" className="booking-secondary" disabled={points.length < 2} onClick={() => setPlay(value => !value)}>{play ? 'Pause playback' : 'Play route'}</button>
            <button type="button" className="booking-secondary" disabled={selectedIndex >= points.length - 1} onClick={() => setSelectedIndex(value => Math.min(points.length - 1, value + 1))}>Next point</button>
          </div>
          <p className="booking-route-time" aria-live="polite">Selected GPS time: {formatTime(selected?.timestamp)}</p>
          {hasMore && <button type="button" className="booking-secondary" disabled={loading} onClick={loadNextPage}>Load more points</button>}
        </>}
      </div>}
    </>}
  </section>;
}

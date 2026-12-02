import React, { useCallback, useMemo, useState } from 'react';
import { Link, useOutletContext } from 'react-router-dom';
import { isDemoMode } from '../services/demoMode';
import { vehicleStatusMeta } from '../services/normalize';
import FleetOpenStreetMap from '../components/maps/FleetOpenStreetMap';
import './Dashboard.css';

const EMPTY_ROWS = [];

function gpsTime(value) {
  if (!value || !Number.isFinite(new Date(value).getTime())) return 'No GPS update';
  return new Intl.DateTimeFormat('en-PH', { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Manila' }).format(new Date(value));
}

function Icon({ name }) {
  const paths = {
    car: <><path d="m3 14 2-6a2 2 0 0 1 1.9-1.4h10.2A2 2 0 0 1 19 8l2 6v5h-2v-2H5v2H3z"/><path d="M5 13h14M6.5 16h.01M17.5 16h.01"/></>,
    pin: <><path d="M20 10c0 5-8 12-8 12S4 15 4 10a8 8 0 1 1 16 0Z"/><circle cx="12" cy="10" r="2.5"/></>,
    check: <path d="m5 12 4 4L19 6"/>,
    trip: <path d="m8 5 11 7-11 7z"/>,
    alert: <><path d="M12 3 2.8 20h18.4L12 3Z"/><path d="M12 9v5m0 3h.01"/></>,
    offline: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
    search: <><circle cx="10.8" cy="10.8" r="6.8"/><path d="m16 16 5 5"/></>,
    filter: <><path d="M4 5h16M7 12h10m-7 7h4"/></>,
    info: <><circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-8h.01"/></>,
    refresh: <><path d="M20 7v5h-5M4 17v-5h5"/><path d="M5.5 9A7 7 0 0 1 18 6l2 6M4 12l2 6a7 7 0 0 0 12.5-3"/></>,
    expand: <><path d="M8 3H3v5m13-5h5v5M3 16v5h5m13-5v5h-5"/></>,
    close: <path d="m6 6 12 12M18 6 6 18"/>,
  };
  return <svg className="dashboard-icon" viewBox="0 0 24 24" aria-hidden="true">{paths[name]}</svg>;
}

function Metric({ icon, label, value, tone, ratio, href }) {
  return <Link to={href} className={`fleet-metric fleet-metric--${tone}`}>
    <span className="fleet-metric-icon"><Icon name={icon}/></span>
    <span className="fleet-metric-copy"><span>{label}</span><strong>{value}</strong></span>
    {ratio !== undefined && <small className="fleet-metric-ratio">{ratio}</small>}
  </Link>;
}

export default function Dashboard() {
  const snapshot = useOutletContext() || { status: 'loading', vehicles: [], bookings: null, alerts: null };
  const [selectedId, setSelectedId] = useState(null);
  const [query, setQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState('all');
  const [typeFilter, setTypeFilter] = useState('all');
  const [gpsOnly, setGpsOnly] = useState(true);
  const [detailsOpen, setDetailsOpen] = useState(true);
  const [vehicleListWidth, setVehicleListWidth] = useState(() => {
    try {
      const savedWidth = Number(window.localStorage.getItem('gfleet.vehicle-list-width'));
      return savedWidth >= 260 && savedWidth <= 520 ? savedWidth : 330;
    } catch {
      return 330;
    }
  });
  const resizeVehicleList = useCallback((width) => {
    const nextWidth = Math.min(520, Math.max(260, width));
    setVehicleListWidth(nextWidth);
    try {
      window.localStorage.setItem('gfleet.vehicle-list-width', String(nextWidth));
    } catch {
      // The list can still be resized when browser storage is unavailable.
    }
  }, []);
  const vehicles = snapshot.vehicles || EMPTY_ROWS;
  const selected = vehicles.find(v => String(v.id) === String(selectedId)) || vehicles[0] || null;
  const openAlerts = snapshot.alerts ? snapshot.alerts.filter(a => !a.acknowledged) : EMPTY_ROWS;
  const attentionIds = new Set(openAlerts.map(a => String(a.vehicleId)));
  const counts = useMemo(() => ({
    total: vehicles.length,
    available: vehicles.filter(v => vehicleStatusMeta(v.status).label === 'Available').length,
    trip: vehicles.filter(v => vehicleStatusMeta(v.status).label === 'Rented').length,
    attention: new Set(openAlerts.map(alert => String(alert.vehicleId)).filter(id => id && id !== 'undefined')).size,
    offline: null,
  }), [vehicles, openAlerts]);
  const filtered = vehicles.filter(v => {
    const term = `${v.model} ${v.plate} ${v.id}`.toLowerCase();
    const status = vehicleStatusMeta(v.status).label.toLowerCase();
    return term.includes(query.toLowerCase())
      && (statusFilter === 'all' || status === statusFilter)
      && (typeFilter === 'all' || String(v.vehicleType).toLowerCase() === typeFilter)
      && (!gpsOnly || (Number.isFinite(v.lat) && Number.isFinite(v.lng)));
  });
  const ratios = total => counts.total ? `${Math.round(total * 100 / counts.total)}%` : '—';
  const lastUpdated = vehicles.reduce((latest, v) => v.recordedAt && (!latest || new Date(v.recordedAt) > new Date(latest)) ? v.recordedAt : latest, null);
  const statsReady = snapshot.status === 'loaded';

  return <div className="dashboard-page">
    <section className="dashboard-heading">
      <div><p className="dashboard-eyebrow">FLEET TRACKING</p><h1>Fleet Live Map</h1><p className="dashboard-location"><Icon name="pin"/> Malaybalay City, Bukidnon</p></div>
      <div className="dashboard-updated"><Icon name="refresh"/><span>{lastUpdated ? `Last updated: ${gpsTime(lastUpdated)}` : snapshot.status === 'loading' ? 'Updating fleet data…' : 'No GPS update available'}</span><Link to="/notifications" aria-label="View alerts" title="View alerts" className="dashboard-bell"><span aria-hidden="true">♧</span>{openAlerts.length > 0 && <i>{openAlerts.length}</i>}</Link></div>
    </section>
    {snapshot.error && <p className="dashboard-error" role="alert">{snapshot.error}</p>}
    <section className="fleet-metrics" aria-label="Fleet summary">
      <Metric icon="car" label="Total Units" value={statsReady ? counts.total : '—'} tone="red" href="/vehicles"/>
      <Metric icon="check" label="Available" value={statsReady ? counts.available : '—'} ratio={statsReady ? ratios(counts.available) : '—'} tone="green" href="/vehicles"/>
      <Metric icon="trip" label="On Trip" value={statsReady ? counts.trip : '—'} ratio={statsReady ? ratios(counts.trip) : '—'} tone="blue" href="/vehicles"/>
      <Metric icon="alert" label="Needs Attention" value={snapshot.alerts ? counts.attention : '—'} ratio={snapshot.alerts ? ratios(counts.attention) : '—'} tone="red" href="/notifications"/>
      <Metric icon="offline" label="Offline" value="—" ratio="Unknown" tone="gray" href="/vehicles"/>
    </section>
    <section className="fleet-workspace" aria-label="Fleet tracking workspace" style={{ '--vehicle-list-width': `${vehicleListWidth}px` }}>
      <article className="fleet-vehicle-card">
        <header className="fleet-list-heading"><h2>Vehicles</h2><span>{vehicles.length} units</span></header>
        <label className="fleet-search"><Icon name="search"/><span className="sr-only">Search vehicle, model, or plate</span><input type="search" value={query} onChange={e => setQuery(e.target.value)} placeholder="Search vehicle, model, or plate..."/></label>
        <div className="fleet-filters">
          <label><Icon name="filter"/><span className="sr-only">Filter by status</span><select value={statusFilter} onChange={e => setStatusFilter(e.target.value)}><option value="all">All Statuses</option><option value="available">Available</option><option value="rented">On Trip</option><option value="maintenance">Maintenance</option></select></label>
          <label><span className="sr-only">Filter by type</span><select value={typeFilter} onChange={e => setTypeFilter(e.target.value)}><option value="all">All Types</option>{Array.from(new Set(vehicles.map(v => v.vehicleType).filter(Boolean))).map(type => <option key={type} value={String(type).toLowerCase()}>{type}</option>)}</select></label>
        </div>
        <label className="fleet-gps-toggle"><input type="checkbox" checked={gpsOnly} onChange={e => setGpsOnly(e.target.checked)}/><span>GPS-enabled vehicles only</span><span className="fleet-info" title="Shows vehicles with recorded coordinates."><Icon name="info"/></span></label>
        <div className="fleet-vehicle-list" role="listbox" aria-label="Vehicles">
          {filtered.map(v => {
            const meta = vehicleStatusMeta(v.status);
            const hasGps = Number.isFinite(v.lat) && Number.isFinite(v.lng);
            const statusTone = attentionIds.has(String(v.id)) ? 'attention' : meta.tone === 'active' ? 'available' : meta.tone === 'idle' ? 'trip' : 'offline';
            return <button type="button" role="option" aria-selected={String(v.id) === String(selected?.id)} key={v.id} onClick={() => { setSelectedId(v.id); setDetailsOpen(true); }} className={`fleet-vehicle-row${String(v.id) === String(selected?.id) ? ' is-selected' : ''}`}>
              <span className="fleet-car-thumb"><Icon name="car"/></span><span className="fleet-vehicle-copy"><strong>{v.model}</strong><small>{v.plate}</small><small className="fleet-gps-time"><i/> {hasGps ? `Last GPS: ${gpsTime(v.recordedAt)}` : 'No GPS data'}</small></span><span className={`fleet-status-pill fleet-status-pill--${statusTone}`}>{meta.label === 'Rented' ? 'On Trip' : meta.label}</span>
            </button>;
          })}
          {!filtered.length && <p className="fleet-no-results">No vehicles match these filters.</p>}
        </div>
      </article>
      <div
        className="fleet-list-resizer"
        role="separator"
        aria-orientation="vertical"
        aria-label="Resize vehicle list"
        aria-valuemin={260}
        aria-valuemax={520}
        aria-valuenow={vehicleListWidth}
        tabIndex={0}
        onPointerDown={event => {
          if (event.pointerType === 'mouse' && event.button !== 0) return;
          event.currentTarget.setPointerCapture(event.pointerId);
          const bounds = event.currentTarget.parentElement.getBoundingClientRect();
          resizeVehicleList(event.clientX - bounds.left);
        }}
        onPointerMove={event => {
          if (event.currentTarget.hasPointerCapture(event.pointerId)) {
            const bounds = event.currentTarget.parentElement.getBoundingClientRect();
            resizeVehicleList(event.clientX - bounds.left);
          }
        }}
        onKeyDown={event => {
          if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
            event.preventDefault();
            resizeVehicleList(vehicleListWidth + (event.key === 'ArrowRight' ? 12 : -12));
          } else if (event.key === 'Home') {
            event.preventDefault();
            resizeVehicleList(260);
          } else if (event.key === 'End') {
            event.preventDefault();
            resizeVehicleList(520);
          }
        }}
      />
      <article className="fleet-map-card">
        <div className="fleet-map-inner">
          <FleetOpenStreetMap vehicles={vehicles} alerts={openAlerts} selectedVehicleId={selected?.id} onSelectVehicle={id => { setSelectedId(id); setDetailsOpen(true); }} dataStatus={snapshot.status} demoMode={isDemoMode} detailsOpen={detailsOpen} onCloseDetails={() => setDetailsOpen(false)} selectedVehicle={selected} lastUpdated={lastUpdated}/>
        </div>
        <footer className="fleet-map-legend"><span>Vehicle status:</span><span><i className="legend-trip"/>On Trip ({statsReady ? counts.trip : '—'})</span><span><i className="legend-available"/>Available ({statsReady ? counts.available : '—'})</span><span><i className="legend-attention"/>Attention ({snapshot.alerts ? counts.attention : '—'})</span><span><i className="legend-offline"/>Offline (—)</span></footer>
      </article>
    </section>
  </div>;
}

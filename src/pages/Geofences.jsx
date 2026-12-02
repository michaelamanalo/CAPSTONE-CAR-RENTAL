import React, { useCallback, useEffect, useMemo, useState } from 'react';
import L from 'leaflet';
import { Circle, MapContainer, Marker, Polygon, Polyline, TileLayer, useMap, useMapEvents } from 'react-leaflet';
import 'leaflet/dist/leaflet.css';
import { Link, useOutletContext } from 'react-router-dom';
import PageHeader from '../components/PageHeader';
import { GEOFENCE_DEMO_EVENT, getVehicleGeofences, setVehicleGeofences } from '../services/geofenceDemoStore';
import { configureGeofenceSimulation, getGeofenceSimulation, stepGeofenceSimulation } from '../services/geofenceSimulatorApi';
import './Geofences.css';

const ROAD = { url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', attribution: '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">OpenStreetMap</a> contributors', maxZoom: 19 };
const SAMPLE_VEHICLE = { id: 'SGT-001', model: 'Demo Toyota Avanza', plate: 'KAF 2187', lat: 8.15752, lng: 125.12768, status: 'Rented' };
const coordinateValid = point => Array.isArray(point) && Number.isFinite(point[0]) && Number.isFinite(point[1]) && Math.abs(point[0]) <= 180 && Math.abs(point[1]) <= 90;

function MapSize() {
  const map = useMap();
  useEffect(() => {
    if (typeof ResizeObserver === 'undefined') return undefined;
    const observer = new ResizeObserver(() => map.invalidateSize({ pan: false }));
    observer.observe(map.getContainer());
    return () => observer.disconnect();
  }, [map]);
  return null;
}

function MapClickHandler({ onMapClick }) {
  useMapEvents({ click: event => onMapClick?.([event.latlng.lng, event.latlng.lat]) });
  return null;
}

function FitGeofences({ vehicle, geofences }) {
  const map = useMap();
  useEffect(() => {
    const bounds = [];
    if (Number.isFinite(vehicle?.lat) && Number.isFinite(vehicle?.lng)) bounds.push([vehicle.lat, vehicle.lng]);
    geofences.filter(fence => fence.active !== false).forEach(fence => {
      if (fence.type === 'polygon') fence.coordinates.forEach(ring => ring.forEach(([lng, lat]) => bounds.push([lat, lng])));
      if (fence.type === 'circle') {
        const delta = fence.radiusMeters / 111_000;
        bounds.push([fence.center.latitude - delta, fence.center.longitude - delta], [fence.center.latitude + delta, fence.center.longitude + delta]);
      }
    });
    if (bounds.length > 1) map.fitBounds(bounds, { padding: [30, 30], maxZoom: 15 });
    else if (bounds.length === 1) map.setView(bounds[0], 15);
  }, [map, vehicle?.id, vehicle?.lat, vehicle?.lng, geofences]);
  return null;
}

function DemoMap({ vehicle, geofences, draft, drawMode, onMapClick, onVertexChange, onCircleCenterChange }) {
  const point = Number.isFinite(vehicle?.lat) && Number.isFinite(vehicle?.lng) ? [vehicle.lat, vehicle.lng] : [8.155, 125.126];
  const marker = L.divIcon({ className: 'geofence-demo-marker', html: '<span aria-hidden="true">●</span>', iconSize: [28, 28], iconAnchor: [14, 14] });
  const draftPositions = draft.type === 'polygon' ? draft.vertices.map(([lng, lat]) => [lat, lng]) : [];
  const completedDraft = draftPositions.length > 2 ? [...draftPositions, draftPositions[0]] : draftPositions;
  return <div className={`geofence-map${drawMode ? ' is-drawing' : ''}`}>
    <MapContainer center={point} zoom={13} minZoom={3} maxZoom={ROAD.maxZoom} scrollWheelZoom zoomControl className="geofence-leaflet">
      <MapSize/><FitGeofences vehicle={vehicle} geofences={geofences}/><MapClickHandler onMapClick={onMapClick}/>
      <TileLayer url={ROAD.url} attribution={ROAD.attribution} maxZoom={ROAD.maxZoom}/>
      {geofences.filter(fence => fence.active !== false).map(fence => {
        const isRestricted = fence.kind === 'restricted';
        const style = { color: isRestricted ? '#df2729' : '#16814c', fillColor: isRestricted ? '#df2729' : '#20a05f', fillOpacity: isRestricted ? 0.15 : 0.18, weight: 3 };
        if (fence.type === 'circle') return <Circle key={fence.id} center={[fence.center.latitude, fence.center.longitude]} radius={fence.radiusMeters} pathOptions={style}/>;
        return <Polygon key={fence.id} positions={fence.coordinates.map(ring => ring.map(([lng, lat]) => [lat, lng]))} pathOptions={style}/>;
      })}
      {draft.type === 'circle' && draft.center && <Circle center={[draft.center[1], draft.center[0]]} radius={draft.radiusMeters || 1} pathOptions={{ color: '#e32225', fillColor: '#e32225', fillOpacity: 0.12, dashArray: '6 5', weight: 3 }}/>}
      {draft.type === 'circle' && draft.center && <Marker position={[draft.center[1], draft.center[0]]} draggable title="Drag circle center" eventHandlers={{ dragend: event => { const { lat, lng } = event.target.getLatLng(); onCircleCenterChange([lng, lat]); } }}/>}
      {draft.type === 'polygon' && draftPositions.length > 1 && <Polyline positions={draftPositions} pathOptions={{ color: '#e32225', dashArray: '6 5', weight: 3 }}/>}
      {draft.type === 'polygon' && draftPositions.length > 2 && <Polygon positions={completedDraft} pathOptions={{ color: '#e32225', fillColor: '#e32225', fillOpacity: 0.08, dashArray: '6 5', weight: 2 }}/>}
      {draft.type === 'polygon' && draft.vertices.map((position, index) => <Marker key={`vertex-${index}`} position={[position[1], position[0]]} draggable eventHandlers={{ dragend: event => { const { lat, lng } = event.target.getLatLng(); onVertexChange(index, [lng, lat]); } }} title={`Boundary vertex ${index + 1}`}/>)}
      <Marker position={point} icon={marker} title={`${vehicle?.model || 'Demo vehicle'} · ${vehicle?.plate || ''}`} alt="Selected vehicle"/>
    </MapContainer>
    <div className="geofence-map-label">DEMO GPS SIMULATION · NOT LIVE TRACKING</div>
    {drawMode && <div className="geofence-draw-hint">{draft.type === 'polygon' ? 'Click to add vertices · drag a vertex to adjust' : 'Click the map to place the circle center'}</div>}
  </div>;
}

function blankDraft(type = 'polygon', kind = 'permitted') {
  return { id: null, name: '', type, kind, active: true, vertices: [], center: null, radiusMeters: 500 };
}

function asDraft(fence) {
  return fence.type === 'circle'
    ? { ...fence, center: [fence.center.longitude, fence.center.latitude], vertices: [] }
    : { ...fence, vertices: fence.coordinates[0].slice(0, -1).map(pair => [...pair]), center: null };
}

function serialiseDraft(draft) {
  const common = { id: draft.id || `demo-fence-${Date.now()}`, name: draft.name.trim(), kind: draft.kind, active: draft.active !== false };
  if (draft.type === 'circle') return { ...common, type: 'circle', center: { longitude: draft.center[0], latitude: draft.center[1] }, radiusMeters: draft.radiusMeters };
  const ring = [...draft.vertices.map(pair => [...pair]), [...draft.vertices[0]]];
  return { ...common, type: 'polygon', coordinates: [ring] };
}

function validateDraft(draft) {
  if (!draft.name.trim()) return 'Enter a name for this geofence.';
  if (draft.type === 'circle') {
    if (!coordinateValid(draft.center)) return 'Click the map to set a circle center.';
    if (!Number.isFinite(draft.radiusMeters) || draft.radiusMeters < 1 || draft.radiusMeters > 200_000) return 'Radius must be between 1 and 200,000 meters.';
    return '';
  }
  if (draft.vertices.length < 3) return 'Add at least three polygon vertices by clicking the map.';
  if (!draft.vertices.every(coordinateValid)) return 'One or more polygon vertices are invalid.';
  const points = draft.vertices;
  const area = Math.abs(points.reduce((sum, [x, y], index) => { const [nextX, nextY] = points[(index + 1) % points.length]; return sum + x * nextY - nextX * y; }, 0));
  if (area < 1e-10) return 'Polygon area must be greater than zero.';
  return '';
}

function publishDemoAlertCount(count) {
  window.dispatchEvent(new CustomEvent('gfleet-demo-geofence-count', { detail: { count } }));
}

export default function Geofences() {
  const snapshot = useOutletContext() || {};
  const vehicles = snapshot.vehicles?.length ? snapshot.vehicles : [SAMPLE_VEHICLE];
  const [query, setQuery] = useState('');
  const [selectedId, setSelectedId] = useState(() => String(vehicles[0]?.id || SAMPLE_VEHICLE.id));
  const vehicle = vehicles.find(item => String(item.id) === String(selectedId)) || vehicles[0] || SAMPLE_VEHICLE;
  const [geofences, setGeofences] = useState(() => getVehicleGeofences(vehicle.id));
  const [draft, setDraft] = useState(null);
  const [drawMode, setDrawMode] = useState(false);
  const [distanceValue, setDistanceValue] = useState('500');
  const [distanceUnit, setDistanceUnit] = useState('m');
  const [simulation, setSimulation] = useState(null);
  const [simulatorEnabled, setSimulatorEnabled] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [savedMessage, setSavedMessage] = useState('');
  const activeCount = simulation?.incidents?.filter(incident => incident.vehicleId === vehicle.id && incident.status === 'active').length || 0;
  const activeIncident = simulation?.incidents?.find(incident => incident.vehicleId === vehicle.id && incident.status === 'active');
  const mapPosition = Number.isFinite(vehicle.lat) && Number.isFinite(vehicle.lng) ? { latitude: vehicle.lat, longitude: vehicle.lng } : { latitude: 8.155, longitude: 125.126 };
  const filteredVehicles = useMemo(() => vehicles.filter(item => `${item.model} ${item.plate} ${item.id}`.toLowerCase().includes(query.toLowerCase())), [vehicles, query]);
  const customerNotice = simulation?.notifications?.find(item => item.channel === 'mobile' && item.incidentId === activeIncident?.id)
    || simulation?.notifications?.find(item => item.channel === 'mobile' && item.recipientId === `demo-customer-${vehicle.id}`);
  const webNotices = simulation?.notifications?.filter(item => item.channel === 'web' && item.incidentId === activeIncident?.id) || [];

  const configure = useCallback(async (targetVehicle, fences) => {
    try {
      const state = await configureGeofenceSimulation({ vehicle: {
        id: String(targetVehicle.id), model: targetVehicle.model, plate: targetVehicle.plate,
        latitude: Number.isFinite(targetVehicle.lat) ? targetVehicle.lat : 8.155,
        longitude: Number.isFinite(targetVehicle.lng) ? targetVehicle.lng : 125.126,
      }, geofences: fences });
      setSimulation(state); setSimulatorEnabled(true);
    } catch (caught) { setSimulatorEnabled(false); setError(`DEMO simulator unavailable: ${caught.message}`); }
  }, []);

  useEffect(() => {
    const assigned = getVehicleGeofences(vehicle.id);
    setGeofences(assigned);
    setDraft(null); setDrawMode(false); setError(''); setSavedMessage('');
    getGeofenceSimulation().then(setSimulation).catch(caught => { setSimulatorEnabled(false); setError(`DEMO simulator unavailable: ${caught.message}`); });
    configure(vehicle, assigned);
  }, [vehicle.id, configure]);

  useEffect(() => {
    const update = event => { if (event.detail?.vehicleId === String(vehicle.id)) setGeofences(getVehicleGeofences(vehicle.id)); };
    window.addEventListener(GEOFENCE_DEMO_EVENT, update);
    return () => window.removeEventListener(GEOFENCE_DEMO_EVENT, update);
  }, [vehicle.id]);
  useEffect(() => { publishDemoAlertCount(activeCount); }, [activeCount]);
  useEffect(() => () => publishDemoAlertCount(0), []);

  const beginCreate = type => { setDraft(blankDraft(type)); setDrawMode(true); setDistanceValue('500'); setDistanceUnit('m'); setError(''); setSavedMessage(''); };
  const beginEdit = fence => { setDraft(asDraft(fence)); setDrawMode(true); setError(''); setSavedMessage(''); };
  const onMapClick = coordinate => {
    if (!drawMode || !draft) return;
    setDraft(current => current.type === 'circle' ? { ...current, center: coordinate } : { ...current, vertices: [...current.vertices, coordinate] });
  };
  const changeVertex = (index, coordinate) => setDraft(current => ({ ...current, vertices: current.vertices.map((value, vertexIndex) => vertexIndex === index ? coordinate : value) }));
  const changeCircleCenter = coordinate => setDraft(current => ({ ...current, center: coordinate }));
  const runSimulation = async action => {
    if (!simulatorEnabled || !geofences.some(fence => fence.active !== false)) return;
    setBusy(true); setError('');
    try { const state = await stepGeofenceSimulation(action, String(vehicle.id)); setSimulation(state); }
    catch (caught) { setError(caught.message); }
    finally { setBusy(false); }
  };
  const save = async () => {
    const message = validateDraft(draft);
    if (message) { setError(message); return; }
    const fence = serialiseDraft(draft);
    const next = draft.id ? geofences.map(item => item.id === draft.id ? fence : item) : [...geofences, fence];
    setVehicleGeofences(vehicle.id, next);
    setGeofences(next); setDraft(null); setDrawMode(false); setSavedMessage(`“${fence.name}” saved to ${vehicle.model}.`); setError('');
    await configure(vehicle, next);
  };
  const updateFence = async (id, changes) => {
    const next = geofences.map(fence => fence.id === id ? { ...fence, ...changes } : fence);
    setVehicleGeofences(vehicle.id, next); setGeofences(next); await configure(vehicle, next);
  };
  const cancelDraft = () => { setDraft(null); setDrawMode(false); setError(''); };
  const selectedAssignment = geofences.filter(fence => fence.active !== false).length;

  return <section className="geofence-page">
    <PageHeader eyebrow="FLEET SAFETY · DEMO MODE" title="Geofence Management" description="Assign permitted operating areas to vehicles and test boundary alerts with isolated simulated GPS."/>
    <div className="geofence-demo-banner" role="note"><strong>DEMO SIMULATOR</strong><span>Assignments are saved in this browser session. All GPS, recipients, incidents, and notifications are synthetic; no database writes or real pushes occur.</span></div>
    {error && <p className="geofence-error" role="alert">{error}</p>}
    {savedMessage && <p className="geofence-saved" role="status">{savedMessage} <Link to="/">View highlighted area on Fleet Tracking →</Link></p>}
    <div className="geofence-management-layout">
      <section className="geofence-map-card">
        <header className="geofence-card-header"><div><span className="geofence-live-dot"/><strong>OpenStreetMap · {vehicle.model}</strong><small>{vehicle.plate}</small></div><span className="geofence-demo-chip">DEMO</span></header>
        <DemoMap vehicle={vehicle} geofences={geofences} draft={draft || blankDraft()} drawMode={drawMode} onMapClick={onMapClick} onVertexChange={changeVertex} onCircleCenterChange={changeCircleCenter}/>
        <footer className="geofence-map-footer"><span><i className="geofence-legend-area"/> Permitted areas</span><span><i className="geofence-legend-restricted"/> Restricted areas</span><span><i className="geofence-legend-car"/> Selected vehicle</span></footer>
      </section>
      <aside className="geofence-side-panel">
        <section className="geofence-panel-card geofence-vehicle-picker">
          <div className="geofence-section-heading"><div><small>VEHICLE FIRST</small><h2>Select vehicle</h2></div><span>{vehicles.length} units</span></div>
          <label className="geofence-search"><span aria-hidden="true">⌕</span><span className="sr-only">Search vehicles</span><input type="search" value={query} onChange={event => setQuery(event.target.value)} placeholder="Search vehicle or plate…"/></label>
          <select aria-label="Select a vehicle" value={vehicle.id} onChange={event => setSelectedId(event.target.value)}>
            {filteredVehicles.map(item => <option key={item.id} value={item.id}>{item.model} · {item.plate}</option>)}
          </select>
          <div className="geofence-vehicle-context"><strong>{vehicle.model}</strong><small>{vehicle.plate} · {vehicle.lat != null && vehicle.lng != null ? 'GPS position available' : 'No GPS data'}</small></div>
        </section>
        <section className="geofence-panel-card">
          <div className="geofence-section-heading"><div><small>ASSIGNED AREAS · {selectedAssignment}</small><h2>Operating boundaries</h2></div><div className="geofence-add-actions"><button type="button" onClick={() => beginCreate('polygon')}>＋ Polygon</button><button type="button" onClick={() => beginCreate('circle')}>＋ Circle</button></div></div>
          {!geofences.length && <p className="geofence-empty">No geofence assigned. Add a polygon or circular area for {vehicle.plate}.</p>}
          <div className="geofence-assignment-list">{geofences.map(fence => <article className={`geofence-assignment${fence.active === false ? ' is-disabled' : ''}`} key={fence.id}>
            <span className={`geofence-assignment-mark ${fence.kind === 'restricted' ? 'is-restricted' : ''}`}/><div className="geofence-assignment-copy"><strong>{fence.name}</strong><small>{fence.type === 'circle' ? `Circle · ${fence.radiusMeters.toLocaleString()} m` : `Polygon · ${fence.coordinates[0].length - 1} vertices`}</small></div>
            <button type="button" className="geofence-edit" onClick={() => beginEdit(fence)}>Edit</button><label className="geofence-active-toggle" title={fence.active === false ? 'Activate boundary' : 'Deactivate boundary'}><input type="checkbox" checked={fence.active !== false} onChange={event => updateFence(fence.id, { active: event.target.checked })}/><span className="sr-only">Active {fence.name}</span></label>
          </article>)}</div>
          {draft && <div className="geofence-editor">
            <div className="geofence-section-heading"><div><small>{draft.id ? 'EDIT BOUNDARY' : 'NEW BOUNDARY'}</small><h2>{draft.type === 'circle' ? 'Circular area' : 'Custom polygon'}</h2></div><button type="button" className="geofence-reset" onClick={cancelDraft}>Cancel</button></div>
            <label className="geofence-field">Name<input value={draft.name} onChange={event => setDraft(current => ({ ...current, name: event.target.value }))} placeholder="e.g. Malaybalay service area" maxLength={80}/></label>
            <label className="geofence-field">Area type<select value={draft.kind} onChange={event => setDraft(current => ({ ...current, kind: event.target.value }))}><option value="permitted">Permitted area</option><option value="restricted">Restricted area</option></select></label>
            {draft.type === 'circle' ? <div className="geofence-radius-row"><label className="geofence-field">Radius<input type="number" min="1" max="200000" value={distanceValue} onChange={event => { setDistanceValue(event.target.value); const value = Number(event.target.value) * (distanceUnit === 'km' ? 1000 : 1); setDraft(current => ({ ...current, radiusMeters: value })); }}/></label><label className="geofence-field">Unit<select value={distanceUnit} onChange={event => { const unit = event.target.value; setDistanceUnit(unit); setDraft(current => ({ ...current, radiusMeters: Number(distanceValue) * (unit === 'km' ? 1000 : 1) })); }}><option value="m">Meters</option><option value="km">Kilometers</option></select></label></div>
              : <div className="geofence-coordinate-review"><div><strong>Vertices</strong><span>{draft.vertices.length} · drag map handles to adjust</span></div>{draft.vertices.map(([lng, lat], index) => <code key={`coordinate-${index}`}>{index + 1}. {lat.toFixed(6)}, {lng.toFixed(6)}</code>)}</div>}
            <label className="geofence-field geofence-active-check"><input type="checkbox" checked={draft.active !== false} onChange={event => setDraft(current => ({ ...current, active: event.target.checked }))}/> Enable this boundary</label>
            <div className="geofence-editor-actions"><button type="button" onClick={cancelDraft}>Cancel</button><button type="button" className="primary" onClick={save}>Save and assign</button></div>
          </div>}
        </section>
        <section className="geofence-panel-card geofence-simulation-card">
          <div className="geofence-section-heading"><div><small>BOUNDARY TEST</small><h2>Simulation controls</h2></div><span className="geofence-demo-chip">DEMO</span></div>
          <p className="geofence-help">Use the selected vehicle and its active assigned areas. Two GPS points confirm a boundary transition.</p>
          {!selectedAssignment && <p className="geofence-empty">Assign an active boundary before simulating a breach.</p>}
          <div className="geofence-controls"><button disabled={busy || !simulatorEnabled || !selectedAssignment} onClick={() => runSimulation('inside')}>1 · Vehicle inside</button><button className="is-danger" disabled={busy || !simulatorEnabled || !selectedAssignment} onClick={() => runSimulation('exit')}>2 · Simulate boundary breach</button><button disabled={busy || !simulatorEnabled || !selectedAssignment} onClick={() => runSimulation('return')}>3 · Simulate return</button></div>
          {!simulatorEnabled && <small className="geofence-offline-note">Start the explicitly enabled non-production simulator to test boundary events.</small>}
          <div className="geofence-incident-status"><span className={activeIncident ? 'is-active' : ''}/><div><strong>{activeIncident ? 'Active incident' : 'No active incident'}</strong><small>{activeIncident ? `${activeIncident.violationType.replaceAll('_', ' ')} · ${activeIncident.acknowledgedAt ? 'acknowledged, still active' : 'awaiting acknowledgement'}` : 'Waiting for a confirmed simulated crossing'}</small></div></div>
          {activeIncident && <button type="button" className="geofence-acknowledge" disabled={busy || activeIncident.acknowledgedAt} onClick={() => runSimulation('acknowledge')}>{activeIncident.acknowledgedAt ? 'Acknowledged · still active' : 'Acknowledge incident'}</button>}
          {simulation?.incidents?.some(incident => incident.vehicleId === vehicle.id && incident.status === 'resolved') && <p className="geofence-resolved" role="status">Vehicle returned inside · incident resolved.</p>}
        </section>
        <section className="geofence-panel-card">
          <div className="geofence-section-heading"><div><small>SIMULATED RECIPIENTS</small><h2>Notification previews</h2></div><span className="geofence-demo-chip">DEMO ONLY</span></div>
          <div className="geofence-notice-block"><strong>Admin and staff web alerts <b>{webNotices.length}</b></strong>{webNotices.length ? webNotices.slice().reverse().map(notice => <article key={notice.id}><small>DEMO · {notice.status} · {notice.eventType}</small><p>{notice.message}</p></article>) : <p>Confirmed breaches create one in-memory alert for authorized staff roles.</p>}</div>
          <div className="geofence-notice-block geofence-customer-preview"><strong>Customer app warning</strong>{customerNotice ? <article><small>DEMO · {customerNotice.status} · Synthetic active-booking customer</small><h3>{customerNotice.title}</h3><p>{customerNotice.message}</p></article> : <p>Only the synthetic customer attached to this demo vehicle’s Active booking can receive a preview.</p>}</div>
        </section>
      </aside>
    </div>
  </section>;
}

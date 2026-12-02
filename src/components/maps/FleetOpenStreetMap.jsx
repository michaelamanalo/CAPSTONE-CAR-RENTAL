import React, { useEffect, useMemo, useState } from 'react';
import L from 'leaflet';
import { Circle, MapContainer, Marker, Polygon, TileLayer, useMap } from 'react-leaflet';
import { Link } from 'react-router-dom';
import 'leaflet/dist/leaflet.css';
import { vehicleStatusMeta } from '../../services/normalize';
import { GEOFENCE_DEMO_EVENT, getVehicleGeofences } from '../../services/geofenceDemoStore';
import './FleetOpenStreetMap.css';

const DEFAULT_CENTER = [8.1552, 125.1261];

// Keep basemap details in one place so a licensed provider can be added later.
const BASEMAPS = {
  road: {
    url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    attribution: '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">OpenStreetMap</a> contributors',
    maxZoom: 19,
  },
};

const validLocation = vehicle => Number.isFinite(vehicle?.lat)
  && Number.isFinite(vehicle?.lng)
  && Math.abs(vehicle.lat) <= 90
  && Math.abs(vehicle.lng) <= 180;

function statusTone(vehicle, hasAlert) {
  if (hasAlert) return 'attention';
  const tone = vehicleStatusMeta(vehicle.status).tone;
  return tone === 'active' ? 'available' : tone === 'idle' ? 'trip' : 'offline';
}

function markerIcon(tone, selected) {
  const className = `gfleet-marker gfleet-marker--${tone}${selected ? ' gfleet-marker--selected' : ''}`;
  return L.divIcon({
    className: 'gfleet-leaflet-icon',
    html: `<span class="${className}" aria-hidden="true"><svg viewBox="0 0 28 36"><path d="M14 1.5C7.1 1.5 1.5 7.1 1.5 14c0 9 12.5 20.5 12.5 20.5S26.5 23 26.5 14C26.5 7.1 20.9 1.5 14 1.5Z"/><circle cx="14" cy="14" r="4.2"/></svg></span>`,
    iconSize: selected ? [38, 46] : [32, 40],
    iconAnchor: selected ? [19, 44] : [16, 38],
  });
}

function FocusOnSelected({ vehicle, geofences }) {
  const map = useMap();
  const vehicleId = vehicle?.id;
  const latitude = vehicle?.lat;
  const longitude = vehicle?.lng;

  useEffect(() => {
    const bounds = [];
    if (Number.isFinite(latitude) && Number.isFinite(longitude)) bounds.push([latitude, longitude]);
    geofences.filter(fence => fence.active !== false).forEach(fence => {
      if (fence.type === 'polygon') fence.coordinates.forEach(ring => ring.forEach(([lng, lat]) => bounds.push([lat, lng])));
      if (fence.type === 'circle') {
        const center = fence.center;
        const radius = fence.radiusMeters / 111_000;
        bounds.push([center.latitude - radius, center.longitude - radius], [center.latitude + radius, center.longitude + radius]);
      }
    });
    if (bounds.length > 1) {
      map.flyToBounds(bounds, { padding: [36, 36], maxZoom: 15, duration: 0.45 });
      return;
    }
    if (Number.isFinite(latitude) && Number.isFinite(longitude)
      && Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180) {
      map.flyTo([latitude, longitude], Math.max(map.getZoom(), 15), { duration: 0.45 });
    }
  }, [map, vehicleId, latitude, longitude, geofences]);

  return null;
}

function InvalidateMapSize() {
  const map = useMap();

  useEffect(() => {
    if (typeof ResizeObserver === 'undefined') return undefined;
    let frame = 0;
    const observer = new ResizeObserver(() => {
      window.cancelAnimationFrame(frame);
      frame = window.requestAnimationFrame(() => map.invalidateSize({ pan: false }));
    });
    observer.observe(map.getContainer());
    return () => {
      window.cancelAnimationFrame(frame);
      observer.disconnect();
    };
  }, [map]);

  return null;
}

function timestamp(value) {
  if (!value || !Number.isFinite(new Date(value).getTime())) return 'No GPS data';
  return new Intl.DateTimeFormat('en-PH', {
    month: 'short', day: 'numeric', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Manila',
  }).format(new Date(value));
}

function CarGlyph() {
  return <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m3 14 2-6a2 2 0 0 1 1.9-1.4h10.2A2 2 0 0 1 19 8l2 6v5h-2v-2H5v2H3zM5 13h14M6.5 16h.01M17.5 16h.01"/></svg>;
}

export default function FleetOpenStreetMap({ vehicles = [], alerts = [], selectedVehicleId, selectedVehicle, onSelectVehicle, dataStatus = 'loading', demoMode = false, detailsOpen = true, onCloseDetails, lastUpdated }) {
  const activeVehicleId = selectedVehicleId ?? selectedVehicle?.id;
  const [geofences, setGeofences] = useState(() => activeVehicleId ? getVehicleGeofences(activeVehicleId) : []);
  useEffect(() => {
    const update = () => setGeofences(activeVehicleId ? getVehicleGeofences(activeVehicleId) : []);
    update();
    window.addEventListener(GEOFENCE_DEMO_EVENT, update);
    return () => window.removeEventListener(GEOFENCE_DEMO_EVENT, update);
  }, [activeVehicleId]);
  const detailVisible = detailsOpen && selectedVehicle;
  const locations = useMemo(() => vehicles.filter(validLocation), [vehicles]);
  const openAlertVehicleIds = useMemo(() => new Set(alerts.map(alert => String(alert.vehicleId))), [alerts]);
  const map = BASEMAPS.road;
  const coordinates = validLocation(selectedVehicle)
    ? `${selectedVehicle.lat.toFixed(5)}, ${selectedVehicle.lng.toFixed(5)}`
    : 'No GPS data';

  return <div className="gfleet-map-wrap">
    <div className="gfleet-map-controlbar">
      <span className="gfleet-map-live-dot"/>
      <strong>{demoMode ? 'DEMO FLEET MAP' : 'LIVE FLEET MAP'}</strong>
      <span className="gfleet-map-last-update">{lastUpdated ? `Last updated: ${timestamp(lastUpdated)}` : dataStatus === 'loading' ? 'Updating fleet data…' : dataStatus === 'error' ? 'Fleet data unavailable' : 'No GPS data'}</span>
      <div className="gfleet-map-switch" role="group" aria-label="Map type">
        <button type="button" className="active" aria-pressed="true" title="OpenStreetMap road tiles">Road</button>
        <button type="button" disabled aria-pressed="false" title="Satellite imagery is unavailable until a licensed provider is configured.">Satellite</button>
      </div>
      <button type="button" className={`gfleet-map-geofence${geofences.some(fence => fence.active !== false) ? ' is-active' : ''}`} disabled title="Assigned active boundaries are highlighted automatically.">Geofence {geofences.filter(fence => fence.active !== false).length}</button>
      {geofences.filter(fence => fence.active !== false).length === 0 && <Link className="gfleet-map-no-geofence" to="/geofences">No geofence assigned · Configure</Link>}
      <button type="button" className="gfleet-map-expand" disabled aria-label="Expand map" title="Map expansion is not available yet."><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 3H3v5m13-5h5v5M3 16v5h5m13-5v5h-5"/></svg></button>
    </div>
    <div className="gfleet-map-surface">
      <MapContainer
        center={DEFAULT_CENTER}
        zoom={12}
        minZoom={3}
        maxZoom={map.maxZoom}
        scrollWheelZoom
        zoomControl
        attributionControl
        className="gfleet-leaflet-map"
      >
        <InvalidateMapSize/>
        <TileLayer url={map.url} attribution={map.attribution} maxZoom={map.maxZoom}/>
        <FocusOnSelected vehicle={selectedVehicle} geofences={geofences}/>
        {geofences.filter(fence => fence.active !== false).map(fence => {
          const isRestricted = fence.kind === 'restricted';
          const style = { color: isRestricted ? '#df2729' : '#16814c', fillColor: isRestricted ? '#df2729' : '#20a05f', fillOpacity: isRestricted ? 0.16 : 0.19, weight: 3 };
          if (fence.type === 'circle') return <Circle key={fence.id} center={[fence.center.latitude, fence.center.longitude]} radius={fence.radiusMeters} pathOptions={style}/>;
          return <Polygon key={fence.id} positions={fence.coordinates.map(ring => ring.map(([lng, lat]) => [lat, lng]))} pathOptions={style}/>;
        })}
        {locations.map(vehicle => {
          const selected = String(vehicle.id) === String(selectedVehicleId ?? selectedVehicle?.id);
          const hasAlert = openAlertVehicleIds.has(String(vehicle.id));
          const tone = statusTone(vehicle, hasAlert);
          return <Marker
            key={vehicle.id}
            position={[vehicle.lat, vehicle.lng]}
            title={`${vehicle.model}, ${vehicle.plate}, ${vehicleStatusMeta(vehicle.status).label}${hasAlert ? ', needs attention' : ''}`}
            alt={`${vehicle.model} vehicle marker`}
            icon={markerIcon(tone, selected)}
            eventHandlers={{ click: () => onSelectVehicle?.(vehicle.id) }}
            zIndexOffset={selected ? 1000 : 0}
          />;
        })}
      </MapContainer>
      {selectedVehicle && !geofences.some(fence => fence.active !== false) && <div className="gfleet-map-no-geofence-state" role="status">No geofence assigned to {selectedVehicle.model}.</div>}
      {!locations.length && <div className="gfleet-map-no-gps" role="status"><strong>No GPS data</strong><span>Vehicles appear on the map when recorded coordinates are available.</span></div>}
      {detailVisible && <aside className="gfleet-vehicle-detail" aria-label="Selected vehicle details">
        <button type="button" className="gfleet-detail-close" aria-label="Close vehicle details" onClick={() => onCloseDetails?.()}>×</button>
        <div className="gfleet-detail-head">
          <span className="gfleet-detail-car"><CarGlyph/></span>
          <div><strong>{selectedVehicle.model}</strong><small>{selectedVehicle.plate}</small></div>
          <span className={`gfleet-detail-status gfleet-detail-status--${statusTone(selectedVehicle, openAlertVehicleIds.has(String(selectedVehicle.id)))}`}>
            {vehicleStatusMeta(selectedVehicle.status).label === 'Rented' ? 'On Trip' : vehicleStatusMeta(selectedVehicle.status).label}
          </span>
        </div>
        <dl className="gfleet-detail-data">
          <div><dt>Driver</dt><dd>—</dd></div>
          <div><dt>Location</dt><dd>{coordinates}</dd></div>
          <div><dt>Coordinates</dt><dd>{coordinates}</dd></div>
          <div><dt>Speed</dt><dd>{validLocation(selectedVehicle) && selectedVehicle.recordedAt ? `${selectedVehicle.speed ?? 0} km/h` : '—'}</dd></div>
          <div><dt>Last GPS Update</dt><dd>{timestamp(selectedVehicle.recordedAt)}</dd></div>
        </dl>
        <div className="gfleet-detail-actions">
          <button type="button" disabled title="Live tracking controls are not available yet">Track Live</button>
          <button type="button" disabled title="Route history is not available yet">View Route</button>
          <button type="button" disabled aria-label="More vehicle actions" title="No additional actions available">•••</button>
        </div>
      </aside>}
    </div>
    <div className="gfleet-map-attribution">{demoMode ? 'DEMO sample telemetry — not live tracking' : 'Latest recorded GPS positions'}</div>
  </div>;
}

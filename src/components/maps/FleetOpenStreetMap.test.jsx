import React, { useState } from 'react';
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import FleetOpenStreetMap from './FleetOpenStreetMap';
import { setVehicleGeofences } from '../../services/geofenceDemoStore';

jest.mock('leaflet', () => ({
  divIcon: options => options,
}));

jest.mock('react-leaflet', () => {
  const ReactModule = jest.requireActual('react');
  return {
    MapContainer: ({ children, ...props }) => ReactModule.createElement('div', { 'data-testid': 'leaflet-map', 'data-zoom': props.zoom }, children),
    TileLayer: props => ReactModule.createElement('div', { 'data-testid': 'tile-layer', 'data-url': props.url, 'data-attribution': props.attribution }),
    Polygon: ({ pathOptions }) => ReactModule.createElement('div', { 'data-testid': 'geofence-boundary', 'data-color': pathOptions.color, 'data-fill': pathOptions.fillColor }),
    Circle: ({ pathOptions }) => ReactModule.createElement('div', { 'data-testid': 'geofence-circle', 'data-color': pathOptions.color, 'data-fill': pathOptions.fillColor }),
    Marker: ({ eventHandlers, position, title }) => ReactModule.createElement('button', { type: 'button', 'aria-label': title, 'data-lat': position[0], 'data-lng': position[1], onClick: eventHandlers.click }, 'Vehicle marker'),
  useMap: () => ({ flyTo: jest.fn(), flyToBounds: jest.fn(), fitBounds: jest.fn(), setView: jest.fn(), getZoom: () => 12, invalidateSize: jest.fn(), getContainer: () => null }),
  };
});

const vehicles = [
  { id: 'v-1', model: 'Toyota Vios', plate: 'ABC-123', status: 'Available', lat: 8.1575, lng: 125.1276, speed: 24, recordedAt: '2026-11-30T02:00:00Z' },
  { id: 'v-2', model: 'Honda Civic', plate: 'XYZ-789', status: 'Rented', lat: 8.162, lng: 125.13, speed: 36, recordedAt: '2026-11-30T02:05:00Z' },
  { id: 'v-3', model: 'Nissan Navara', plate: 'DEF-456', status: 'Available', lat: null, lng: null, speed: 0, recordedAt: null },
];

function ControlledMap() {
  const [selectedId, setSelectedId] = useState('v-1');
  const selectedVehicle = vehicles.find(vehicle => vehicle.id === selectedId);
  return <FleetOpenStreetMap
    vehicles={vehicles}
    alerts={[{ vehicleId: 'v-2' }]}
    selectedVehicleId={selectedId}
    selectedVehicle={selectedVehicle}
    onSelectVehicle={setSelectedId}
    dataStatus="loaded"
    demoMode
  />;
}

test('uses OpenStreetMap tiles and renders markers from recorded GPS coordinates', () => {
  render(<MemoryRouter><ControlledMap/></MemoryRouter>);

  expect(screen.getByTestId('leaflet-map')).toBeInTheDocument();
  expect(screen.getByTestId('tile-layer')).toHaveAttribute('data-url', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
  expect(screen.getByTestId('tile-layer')).toHaveAttribute('data-attribution', expect.stringContaining('OpenStreetMap'));
  expect(screen.getAllByRole('button', { name: /Toyota Vios|Honda Civic/ })).toHaveLength(2);
  expect(screen.getByText('DEMO FLEET MAP')).toBeInTheDocument();
  expect(screen.getByText('DEMO sample telemetry — not live tracking')).toBeInTheDocument();
});

test('selecting a map marker updates the selected vehicle details', () => {
  render(<MemoryRouter><ControlledMap/></MemoryRouter>);

  fireEvent.click(screen.getByRole('button', { name: /Honda Civic/ }));

  expect(screen.getByRole('complementary', { name: 'Selected vehicle details' })).toHaveTextContent('Honda Civic');
  expect(screen.getByRole('complementary', { name: 'Selected vehicle details' })).toHaveTextContent('On Trip');
  expect(screen.getByRole('complementary', { name: 'Selected vehicle details' })).toHaveTextContent('8.16200, 125.13000');
  expect(screen.getByRole('button', { name: 'Satellite' })).toBeDisabled();
  expect(screen.getByRole('button', { name: 'Satellite' }).getAttribute('title')).toContain('licensed provider');
});

test('shows No GPS data for a selected vehicle without coordinates and does not create a marker', () => {
  const vehicleWithoutGps = vehicles[2];
  render(<MemoryRouter><FleetOpenStreetMap
    vehicles={[vehicleWithoutGps]}
    selectedVehicleId={vehicleWithoutGps.id}
    selectedVehicle={vehicleWithoutGps}
    dataStatus="loaded"
  /></MemoryRouter>);

  expect(
  screen.getByText('No GPS data', {
    selector: '.gfleet-map-no-gps strong'
  })
).toBeInTheDocument();
  expect(screen.getByRole('complementary', { name: 'Selected vehicle details' })).toHaveTextContent('No GPS data');
  expect(screen.queryByRole('button', { name: /Nissan Navara/ })).not.toBeInTheDocument();
});

test('selection switches assigned boundaries and shows the no-assignment shortcut', () => {
  window.sessionStorage.clear();
  setVehicleGeofences('v-2', [{ id: 'fence-2', name: 'Service zone', type: 'polygon', kind: 'permitted', active: true, coordinates: [[[125.12, 8.15], [125.14, 8.15], [125.14, 8.17], [125.12, 8.17], [125.12, 8.15]]] }]);
  render(<MemoryRouter><ControlledMap/></MemoryRouter>);
  expect(screen.getByText(/No geofence assigned to Toyota Vios/)).toBeInTheDocument();
  expect(screen.getByRole('link', { name: /No geofence assigned · Configure/ })).toHaveAttribute('href', '/geofences');

  fireEvent.click(screen.getByRole('button', { name: /Honda Civic/ }));
  expect(screen.getByTestId('geofence-boundary')).toHaveAttribute('data-color', '#16814c');
  expect(screen.queryByText(/No geofence assigned to Honda Civic/)).not.toBeInTheDocument();

  fireEvent.click(screen.getByRole('button', { name: /Toyota Vios/ }));
  expect(screen.queryByTestId('geofence-boundary')).not.toBeInTheDocument();
  expect(screen.getByText(/No geofence assigned to Toyota Vios/)).toBeInTheDocument();
});

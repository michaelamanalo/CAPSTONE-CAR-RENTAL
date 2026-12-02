import React from 'react';
import { MemoryRouter } from 'react-router-dom';
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import Geofences from './Geofences';
import { archiveGeofence, createGeofence, getGeofences, updateGeofence } from '../services/api';

const mockVehicleId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
jest.mock('react-router-dom', () => ({
  ...jest.requireActual('react-router-dom'),
  useOutletContext: () => ({ vehicles: [{ id: mockVehicleId, model: 'Toyota Avanza', plate: 'KAF 2187', lat: 8.155, lng: 125.126 }] }),
}));
jest.mock('../services/demoMode', () => ({ isDemoMode: false }));
jest.mock('../services/api', () => ({
  archiveGeofence: jest.fn(), createGeofence: jest.fn(), getGeofences: jest.fn(), updateGeofence: jest.fn(),
}));
jest.mock('../services/geofenceSimulatorApi', () => ({
  configureGeofenceSimulation: jest.fn(), getGeofenceSimulation: jest.fn(), stepGeofenceSimulation: jest.fn(),
}));
jest.mock('leaflet', () => ({ divIcon: () => ({}) }));
jest.mock('react-leaflet', () => {
  const ReactModule = jest.requireActual('react');
  const element = name => ({ children }) => ReactModule.createElement('div', { 'data-leaflet': name }, children);
  return {
    Circle: element('circle'), MapContainer: element('map'), Marker: element('marker'), Polygon: element('polygon'),
    Polyline: element('polyline'), TileLayer: element('tiles'),
    useMap: () => ({ invalidateSize: jest.fn(), fitBounds: jest.fn(), setView: jest.fn() }),
    useMapEvents: handlers => { globalThis.__gfleetTestMapClick = handlers.click; return null; },
  };
});

const vehicleId = mockVehicleId;
const geofenceId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const polygon = {
  type: 'polygon', kind: 'permitted', coordinates: [[[125.11, 8.14], [125.14, 8.14], [125.14, 8.17], [125.11, 8.17], [125.11, 8.14]]],
};
const saved = { geofence_id: geofenceId, vehicle_id: vehicleId, name: 'Saved area', description: 'Office base', is_active: true, coordinates_json: polygon };

beforeEach(() => {
  jest.clearAllMocks();
  getGeofences.mockResolvedValue({ success: true, data: [saved] });
  updateGeofence.mockResolvedValue({ success: true, data: {} });
  archiveGeofence.mockResolvedValue({ success: true, data: {} });
  createGeofence.mockResolvedValue({ success: true, data: {} });
});

function renderPage() {
  return render(<MemoryRouter><Geofences /></MemoryRouter>);
}

test('loads live vehicle assignments through the protected API and keeps demo controls hidden', async () => {
  renderPage();
  expect(await screen.findByText('Saved area')).toBeInTheDocument();
  expect(getGeofences).toHaveBeenCalledWith(vehicleId);
  expect(screen.queryByText('DEMO SIMULATOR')).not.toBeInTheDocument();
  expect(screen.queryByRole('heading', { name: 'Simulation controls' })).not.toBeInTheDocument();
});

test('creates and refreshes a live circle using longitude/latitude API geometry', async () => {
  getGeofences.mockResolvedValueOnce({ success: true, data: [] }).mockResolvedValueOnce({ success: true, data: [saved] });
  renderPage();
  await waitFor(() => expect(getGeofences).toHaveBeenCalledWith(vehicleId));
  fireEvent.click(screen.getByRole('button', { name: /Circle/ }));
  fireEvent.change(screen.getByLabelText('Name'), { target: { value: 'New circle' } });
  act(() => globalThis.__gfleetTestMapClick?.({ latlng: { lat: 8.155, lng: 125.126 } }));
  fireEvent.click(screen.getByRole('button', { name: 'Save and assign' }));
  await waitFor(() => expect(createGeofence).toHaveBeenCalledWith(expect.objectContaining({
    vehicleId, name: 'New circle',
    geometry: { type: 'circle', kind: 'permitted', center: { latitude: 8.155, longitude: 125.126 }, radiusMeters: 500 },
  })));
  await waitFor(() => expect(getGeofences).toHaveBeenCalledTimes(2));
});

test('edits, deactivates, and archives saved live geofences through API routes', async () => {
  renderPage();
  await screen.findByText('Saved area');
  fireEvent.click(screen.getByRole('button', { name: 'Edit' }));
  fireEvent.change(screen.getByLabelText('Name'), { target: { value: 'Updated area' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save and assign' }));
  await waitFor(() => expect(updateGeofence).toHaveBeenCalledWith(expect.objectContaining({
    id: geofenceId, name: 'Updated area', active: true,
    geometry: { type: 'polygon', kind: 'permitted', coordinates: polygon.coordinates },
  })));
  await waitFor(() => expect(screen.queryByLabelText('Description')).not.toBeInTheDocument());
  fireEvent.click(screen.getByRole('button', { name: /Archive Saved area/ }));
  fireEvent.click(screen.getByRole('button', { name: 'Confirm archive' }));
  await waitFor(() => expect(archiveGeofence).toHaveBeenCalledWith(geofenceId));
});

test('shows API failures without loading browser-local demo assignments', async () => {
  getGeofences.mockResolvedValue({ success: false, error: { message: 'Geofence persistence is not enabled.' } });
  renderPage();
  expect(await screen.findByRole('alert')).toHaveTextContent('Geofence persistence is not enabled.');
  expect(screen.queryByText('Demo permitted service area')).not.toBeInTheDocument();
});

import { MemoryRouter } from 'react-router-dom';
import React from 'react';
import {
  act,
  fireEvent,
  render,
  screen,
  waitFor,
} from '@testing-library/react';

import Geofences from './Geofences';

jest.mock('../services/demoMode', () => ({ isDemoMode: true }));

import {
  configureGeofenceSimulation,
  getGeofenceSimulation,
  stepGeofenceSimulation,
} from '../services/geofenceSimulatorApi';

// Mock Leaflet
jest.mock('leaflet', () => ({
  divIcon: () => ({}),
}));

// Mock React-Leaflet
jest.mock('react-leaflet', () => {
  const ReactModule = jest.requireActual('react');

  const element = name => ({ children }) =>
    ReactModule.createElement(
      'div',
      { 'data-leaflet': name },
      children
    );

  return {
    Circle: element('circle'),
    MapContainer: element('map'),
    Marker: element('marker'),
    Polygon: element('polygon'),
    Polyline: element('polyline'),
    TileLayer: element('tiles'),

    useMap: () => ({
      invalidateSize: jest.fn(),
      fitBounds: jest.fn(),
      setView: jest.fn(),
    }),

    useMapEvents: handlers => {
      globalThis.__gfleetTestMapClick = handlers.click;
      return null;
    },
  };
});

// Mock simulator API
jest.mock('../services/geofenceSimulatorApi', () => ({
  configureGeofenceSimulation: jest.fn(),
  getGeofenceSimulation: jest.fn(),
  stepGeofenceSimulation: jest.fn(),
}));

// Synthetic demo state
const baseState = {
  label: 'DEMO',

  geofence: {
    id: 'demo-service-area',
    name: 'Demo permitted service area',
    kind: 'permitted',
    type: 'polygon',
    coordinates: [[
      [125.113, 8.143],
      [125.139, 8.143],
      [125.139, 8.169],
      [125.113, 8.169],
      [125.113, 8.143],
    ]],
  },

  vehicle: {
    id: 'SGT-001',
    model: 'Demo Toyota Avanza',
    label: 'Demo Toyota Avanza',
    plate: 'KAF 2187',
  },

  selectedVehicleId: 'SGT-001',
  geofences: [],

  position: {
    latitude: 8.155,
    longitude: 125.126,
  },

  incidents: [],
  notifications: [],
  events: [],
  deliveries: [],
};

beforeEach(() => {
  jest.resetAllMocks();

  getGeofenceSimulation.mockResolvedValue(baseState);
  configureGeofenceSimulation.mockResolvedValue(baseState);

  stepGeofenceSimulation.mockResolvedValue({
    ...baseState,

    incidents: [{
      id: 'incident-demo',
      vehicleId: 'SGT-001',
      status: 'active',
      violationType: 'permitted_area_exit',
      acknowledgedAt: null,
    }],

    notifications: [
      {
        id: 'notice-web',
        incidentId: 'incident-demo',
        channel: 'web',
        recipientId: 'demo-staff',
        status: 'sent',
        eventType: 'incident.created',
        message: 'Demo Toyota Avanza · KAF 2187 · permitted area exit.',
        demo: true,
        label: 'DEMO',
      },
      {
        id: 'notice-mobile',
        incidentId: 'incident-demo',
        channel: 'mobile',
        recipientId: 'demo-customer-01',
        status: 'sent',
        eventType: 'incident.created',
        title: 'Geofence Boundary Alert',
        message:
          'Your rented vehicle has exited its permitted service area. Please return to the authorized area or contact SGT Car Rentals.',
        demo: true,
        label: 'DEMO',
      },
    ],

    deliveries: [],
  });
});

test(
  'shows an explicit DEMO map and customer warning after a simulated boundary crossing',
  async () => {
    render(
      <MemoryRouter>
      <Geofences />
      </MemoryRouter>
     );

    expect(
      await screen.findByText(
        'DEMO GPS SIMULATION · NOT LIVE TRACKING'
      )
    ).toBeInTheDocument();

    const breachButton = screen.getByRole('button', {
      name: /Simulate boundary breach/i,
    });

    await waitFor(() => {
      expect(breachButton).toBeEnabled();
    });

    fireEvent.click(breachButton);

    await waitFor(() => {
      expect(stepGeofenceSimulation).toHaveBeenCalledWith(
        'exit',
        'SGT-001'
      );
    });

    expect(
      await screen.findByText('Active incident')
    ).toBeInTheDocument();

    expect(
      await screen.findByText('Geofence Boundary Alert')
    ).toBeInTheDocument();

    expect(
      screen.getByText(
        'DEMO · sent · Synthetic active-booking customer'
      )
    ).toBeInTheDocument();
  }
);

test(
  'reports a disabled simulator and keeps boundary controls unavailable',
  async () => {
    getGeofenceSimulation.mockRejectedValueOnce(
      new Error('Not found.')
    );

    render(
      <MemoryRouter>
      <Geofences />
      </MemoryRouter>
    );

    expect(
      await screen.findByRole('alert')
    ).toHaveTextContent('DEMO simulator unavailable');

    expect(
      screen.getByRole('button', {
        name: /Simulate boundary breach/i,
      })
    ).toBeDisabled();
    expect(configureGeofenceSimulation).not.toHaveBeenCalled();
  }
);

test(
  'creates and saves a polygon assignment with editable map vertices',
  async () => {
    window.sessionStorage.clear();

    const { setVehicleGeofences } = require(
      '../services/geofenceDemoStore'
    );

    setVehicleGeofences('SGT-001', []);

    render(
      <MemoryRouter>
      <Geofences />
      </MemoryRouter>
    );

    await waitFor(() => {
      expect(configureGeofenceSimulation).toHaveBeenCalled();
    });

    fireEvent.click(
      screen.getByRole('button', {
        name: /Polygon/,
      })
    );

    fireEvent.change(screen.getByLabelText('Name'), {
      target: {
        value: 'Downtown service area',
      },
    });

    act(() => {
      globalThis.__gfleetTestMapClick({
        latlng: { lat: 8.15, lng: 125.12 },
      });

      globalThis.__gfleetTestMapClick({
        latlng: { lat: 8.15, lng: 125.13 },
      });

      globalThis.__gfleetTestMapClick({
        latlng: { lat: 8.16, lng: 125.13 },
      });
    });

    expect(
      screen.getByText('3 · drag map handles to adjust')
    ).toBeInTheDocument();

    fireEvent.click(
      screen.getByRole('button', {
        name: 'Save and assign',
      })
    );

    expect(
      await screen.findByText(
        '“Downtown service area” saved to Demo Toyota Avanza.'
      )
    ).toBeInTheDocument();

    expect(
      configureGeofenceSimulation
    ).toHaveBeenLastCalledWith(
      expect.objectContaining({
        vehicle: expect.objectContaining({
          id: 'SGT-001',
        }),

        geofences: [
          expect.objectContaining({
            name: 'Downtown service area',
            type: 'polygon',
            coordinates: expect.any(Array),
          }),
        ],
      })
    );
  }
);


test('disables the simulator if configuration fails after availability succeeds', async () => {
  configureGeofenceSimulation.mockRejectedValueOnce(new Error('Configuration rejected.'));
  render(<MemoryRouter><Geofences /></MemoryRouter>);
  expect(await screen.findByRole('alert')).toHaveTextContent('Configuration rejected.');
  expect(screen.getByRole('button', { name: /Simulate boundary breach/i })).toBeDisabled();
  expect(stepGeofenceSimulation).not.toHaveBeenCalled();
});

test('rejects a crossed polygon without saving a demo assignment', async () => {
  window.sessionStorage.clear();
  const { getVehicleGeofences, setVehicleGeofences } = require('../services/geofenceDemoStore');
  setVehicleGeofences('SGT-001', []);
  render(<MemoryRouter><Geofences /></MemoryRouter>);
  await waitFor(() => expect(configureGeofenceSimulation).toHaveBeenCalled());
  fireEvent.click(screen.getByRole('button', { name: /Polygon/ }));
  fireEvent.change(screen.getByLabelText('Name'), { target: { value: 'Invalid crossed polygon' } });
  act(() => {
    [
      [8.15, 125.12],
      [8.18, 125.16],
      [8.19, 125.12],
      [8.15, 125.15],
    ].forEach(([lat, lng]) => globalThis.__gfleetTestMapClick({ latlng: { lat, lng } }));
  });
  fireEvent.click(screen.getByRole('button', { name: 'Save and assign' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Polygon edges cannot cross each other.');
  expect(getVehicleGeofences('SGT-001')).toEqual([]);
  expect(configureGeofenceSimulation).toHaveBeenCalledTimes(1);
});


test('requires confirmation before deleting a demo vehicle geofence', async () => {
  window.sessionStorage.clear();
  const { getVehicleGeofences, setVehicleGeofences } = require('../services/geofenceDemoStore');
  setVehicleGeofences('SGT-001', [baseState.geofence]);
  render(<MemoryRouter><Geofences /></MemoryRouter>);
  await waitFor(() => expect(configureGeofenceSimulation).toHaveBeenCalled());
  fireEvent.click(screen.getByRole('button', { name: /Delete Demo permitted service area/ }));
  expect(getVehicleGeofences('SGT-001')).toHaveLength(1);
  fireEvent.click(screen.getByRole('button', { name: 'Cancel' }));
  expect(getVehicleGeofences('SGT-001')).toHaveLength(1);
  fireEvent.click(screen.getByRole('button', { name: /Delete Demo permitted service area/ }));
  fireEvent.click(screen.getByRole('button', { name: 'Confirm delete' }));
  expect(getVehicleGeofences('SGT-001')).toHaveLength(0);
  expect(await screen.findByText(/removed from Demo Toyota Avanza/)).toBeInTheDocument();
  expect(configureGeofenceSimulation).toHaveBeenLastCalledWith(expect.objectContaining({ geofences: [] }));
});


test('loads the existing circle radius when editing an assignment', async () => {
  window.sessionStorage.clear();
  const { setVehicleGeofences } = require('../services/geofenceDemoStore');
  setVehicleGeofences('SGT-001', [{
    id: 'test-circle', name: 'Service Circle', type: 'circle', kind: 'permitted', active: true,
    center: { latitude: 8.15, longitude: 125.12 }, radiusMeters: 1800,
  }]);
  render(<MemoryRouter><Geofences /></MemoryRouter>);
  await waitFor(() => expect(configureGeofenceSimulation).toHaveBeenCalled());
  fireEvent.click(screen.getByRole('button', { name: 'Edit' }));
  expect(screen.getByLabelText('Radius')).toHaveValue(1800);
  expect(screen.getByLabelText('Unit')).toHaveValue('m');
});

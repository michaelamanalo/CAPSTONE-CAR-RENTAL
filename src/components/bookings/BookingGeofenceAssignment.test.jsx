import React from 'react';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import BookingGeofenceAssignment from './BookingGeofenceAssignment';
import { assignBookingGeofence, getBookingGeofenceAssignment, searchBookingGeofenceBoundaries } from '../../services/api';

jest.mock('../../services/api', () => ({
  assignBookingGeofence: jest.fn(), getBookingGeofenceAssignment: jest.fn(), searchBookingGeofenceBoundaries: jest.fn(),
}));
jest.mock('react-leaflet', () => ({
  GeoJSON: () => <div data-testid="boundary-shape"/>, MapContainer: ({ children }) => <div>{children}</div>,
  TileLayer: () => null, useMap: () => ({ fitBounds: jest.fn() }),
}));

const boundary = {
  candidateId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  name: 'Bukidnon', displayName: 'Bukidnon, Northern Mindanao, Philippines', country: 'Philippines',
  administrativeLevel: '4', sourceProvider: 'nominatim', sourceId: 'relation/48393',
  geometry: { type: 'Polygon', coordinates: [[[124, 7], [125, 7], [125, 8], [124, 7]]] },
};

beforeEach(() => {
  getBookingGeofenceAssignment.mockResolvedValue({ success: true, data: null });
  searchBookingGeofenceBoundaries.mockResolvedValue({ success: true, data: { results: [boundary], unavailable: false } });
  assignBookingGeofence.mockResolvedValue({ success: true, data: { ...boundary, assignment_status: 'ready' } });
});

test('staff search is submit-driven, previews a real boundary, and confirms booking assignment', async () => {
  const onReadinessChange = jest.fn();
  await act(async () => { render(<BookingGeofenceAssignment booking={{ booking_id: 'booking-1', booking_status: 'Approved' }} openInitially onReadinessChange={onReadinessChange}/>); });
  await screen.findByText('Geofence Not Set');
  await userEvent.type(screen.getByRole('textbox', { name: 'Search administrative area' }), 'Bukidnon, Philippines');
  expect(searchBookingGeofenceBoundaries).not.toHaveBeenCalled();
  await userEvent.click(screen.getByRole('button', { name: 'Search boundaries' }));
  expect(await screen.findByRole('button', { name: /Bukidnon.*Province.*Philippines/ })).toBeInTheDocument();
  expect(searchBookingGeofenceBoundaries).toHaveBeenCalledWith('Bukidnon, Philippines');
  await userEvent.click(screen.getByRole('button', { name: /Bukidnon.*Province.*Philippines/ }));
  expect(screen.getByTestId('boundary-shape')).toBeInTheDocument();
  await userEvent.click(screen.getByRole('button', { name: 'Confirm and Save Geofence' }));
  await waitFor(() => expect(assignBookingGeofence).toHaveBeenCalledWith('booking-1', { candidate_id: boundary.candidateId }));
  expect(await screen.findByText('Geofence Ready')).toBeInTheDocument();
  expect(onReadinessChange).toHaveBeenLastCalledWith(true);
});

test('active booking assignment is read-only and reports unavailable GPS without inventing a location', async () => {
  getBookingGeofenceAssignment.mockResolvedValue({ success: true, data: { ...boundary, assignment_status: 'active' } });
  await act(async () => { render(<BookingGeofenceAssignment booking={{ booking_id: 'booking-1', booking_status: 'Active' }}/>); });
  expect(await screen.findByText('Geofence Ready')).toBeInTheDocument();
  expect(screen.getByText('Monitoring status: unavailable')).toBeInTheDocument();
  expect(screen.getByTestId('boundary-shape')).toBeInTheDocument();
  expect(screen.queryByRole('button', { name: /Change Geofence/ })).not.toBeInTheDocument();
  expect(assignBookingGeofence).not.toHaveBeenCalled();
});

test('a ready worker heartbeat does not claim vehicle-specific GPS freshness', async () => {
  getBookingGeofenceAssignment.mockResolvedValue({ success: true, data: { ...boundary, assignment_status: 'active' } });
  await act(async () => { render(<BookingGeofenceAssignment booking={{ booking_id: 'booking-1', booking_status: 'Active' }} gpsMonitoringOperational/>); });
  expect(await screen.findByText('GPS worker status: available')).toBeInTheDocument();
  expect(screen.getByText(/Vehicle location and GPS freshness are unverified/)).toBeInTheDocument();
});

test('unavailable search results stay explicit and cannot be saved as a geofence', async () => {
  searchBookingGeofenceBoundaries.mockResolvedValue({ success: true, data: { results: [], unavailable: true } });
  await act(async () => { render(<BookingGeofenceAssignment booking={{ booking_id: 'booking-1', booking_status: 'Approved' }} openInitially/>); });
  await screen.findByText('Geofence Not Set');
  await userEvent.type(screen.getByRole('textbox', { name: 'Search administrative area' }), 'Remote area');
  await userEvent.click(screen.getByRole('button', { name: 'Search boundaries' }));
  expect(await screen.findByText('No reliable administrative boundary is available for this search.')).toBeInTheDocument();
  expect(screen.getByRole('button', { name: 'Confirm and Save Geofence' })).toBeDisabled();
  expect(assignBookingGeofence).not.toHaveBeenCalled();
});

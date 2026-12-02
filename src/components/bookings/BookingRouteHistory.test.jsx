import React from 'react';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import BookingRouteHistory from './BookingRouteHistory';
import { getBookingRouteHistory } from '../../services/api';

jest.mock('leaflet', () => ({
  divIcon: options => options,
  latLngBounds: points => ({ isValid: () => points.length > 0 }),
}));
jest.mock('react-leaflet', () => ({
  MapContainer: ({ children }) => <div data-testid="map">{children}</div>,
  Marker: ({ title }) => <span data-testid="marker">{title}</span>,
  Polyline: () => <span data-testid="route-line" />,
  TileLayer: () => <span data-testid="tiles" />,
  useMap: () => ({ fitBounds: jest.fn() }),
}));
jest.mock('../../services/api', () => ({ getBookingRouteHistory: jest.fn() }));

const booking = { booking_id: 'booking-1', booking_status: 'Completed', actual_pickup_at: '2026-10-01T10:00:00Z', actual_return_at: '2026-10-01T12:00:00Z' };

beforeEach(() => getBookingRouteHistory.mockReset());

test('shows truthful empty state for a booking without pickup', () => {
  render(<BookingRouteHistory booking={{ ...booking, booking_status: 'Approved', actual_pickup_at: null }} />);
  expect(screen.getByText('No route history available for this booking.')).toBeInTheDocument();
  expect(screen.queryByRole('button', { name: 'View Rental Route' })).not.toBeInTheDocument();
  expect(getBookingRouteHistory).not.toHaveBeenCalled();
});

test('renders sorted historical route and supports selected point navigation/playback', async () => {
  getBookingRouteHistory.mockResolvedValue({ success: true, data: { source: 'Not recorded', has_more: false, points: [
    { latitude: 14.6, longitude: 121, timestamp: '2026-10-01T11:00:00Z' },
    { latitude: 14.5, longitude: 120.9, timestamp: '2026-10-01T10:30:00Z' },
  ] } });
  render(<BookingRouteHistory booking={booking} />);
  fireEvent.click(screen.getByRole('button', { name: 'View Rental Route' }));
  expect(await screen.findByTestId('route-line')).toBeInTheDocument();
  expect(screen.getByText(/2 recorded points loaded/)).toBeInTheDocument();
  expect(screen.getByText(/GPS source: Not recorded/)).toBeInTheDocument();
  expect(screen.getByText(/Oct 1, 2026, 6:30:00 PM/)).toBeInTheDocument();
  expect(screen.getAllByTestId('marker')).toHaveLength(3);
  fireEvent.click(screen.getByRole('button', { name: 'Next point' }));
  await waitFor(() => expect(screen.getByText(/Oct 1, 2026, 7:00:00 PM/)).toBeInTheDocument());
  fireEvent.click(screen.getByRole('button', { name: 'Play route' }));
  expect(screen.getByRole('button', { name: 'Pause playback' })).toBeInTheDocument();
  expect(getBookingRouteHistory).toHaveBeenCalledWith('booking-1', { limit: 500, offset: 0 });
});

import React from 'react';
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import Bookings from './Bookings';
import { getBookingEngineStatus, getBookings, getStaffBookings, getVehicles } from '../services/api';

jest.mock('../services/api', () => ({
  getBookingEngineStatus: jest.fn(), getBookings: jest.fn(), getStaffBookings: jest.fn(),
  getStaffBookingDetails: jest.fn(), searchBookingCustomers: jest.fn(), createBookingCustomer: jest.fn(), createStaffBooking: jest.fn(),
  getBookingGeofenceAssignment: jest.fn(), searchBookingGeofenceBoundaries: jest.fn(), assignBookingGeofence: jest.fn(),
  getVehicleAvailability: jest.fn(), getVehicles: jest.fn(), approveBooking: jest.fn(), rejectBooking: jest.fn(),
  cancelBooking: jest.fn(), pickupBooking: jest.fn(), returnBooking: jest.fn(),
}));
jest.mock('react-leaflet', () => ({ MapContainer: ({ children }) => <div>{children}</div>, Marker: () => null, Polyline: () => null, GeoJSON: () => null, TileLayer: () => null, useMap: () => ({ fitBounds: jest.fn() }) }));

beforeEach(() => {
  window.sessionStorage.clear();
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: false, database_enabled: false, staff_rpcs_ready: false, customer_create_ready: false } });
  getStaffBookings.mockResolvedValue({ success: true, data: [{ booking_id: 'booking-1', customer_id: 'customer-1', vehicle_id: 'vehicle-1', booking_status: 'Pending', start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00', total_amount: 2000 }], meta: { total_count: 120 } });
  getBookings.mockResolvedValue({ success: true, data: [] });
  getVehicles.mockResolvedValue({ success: true, data: [] });
  require('../services/api').getStaffBookingDetails.mockResolvedValue({ success: false, error: { message: 'RPC pending review' } });
  require('../services/api').getBookingGeofenceAssignment.mockResolvedValue({ success: true, data: null });
  require('../services/api').searchBookingGeofenceBoundaries.mockResolvedValue({ success: true, data: { results: [], unavailable: true } });
  require('../services/api').assignBookingGeofence.mockResolvedValue({ success: false, error: { message: 'RPC pending review' } });
  require('../services/api').approveBooking.mockResolvedValue({ success: true, data: {} });
  require('../services/api').searchBookingCustomers.mockResolvedValue({ success: true, data: [{ customer_id: 'customer-1', name: 'June Santos', phone_number: '09170000000' }] });
  require('../services/api').createStaffBooking.mockResolvedValue({ success: false, error: { message: 'Network error' } });
});

test('renders the semantic booking tabs and keeps missing customer details explicit', async () => {
  render(<Bookings />);
  expect(await screen.findByRole('tab', { name: 'Booking Requests' })).toHaveAttribute('aria-selected', 'true');
  expect(await screen.findByText('Customer details unavailable')).toBeInTheDocument();
  expect(getStaffBookings).toHaveBeenCalledWith(expect.objectContaining({ status: 'Pending', limit: 50, offset: 0 }));
});

test('does not loop when the staff list RPC is unavailable and the legacy booking list succeeds', async () => {
  getStaffBookings.mockResolvedValue({ success: false, error: { code: 'RPC_UNAVAILABLE', message: 'Staff RPC unavailable' } });
  getBookings.mockResolvedValue({ success: true, data: [{ booking_id: 'fallback-booking', customer_id: 'customer-1', vehicle_id: 'vehicle-1', booking_status: 'Pending' }] });
  render(<React.StrictMode><Bookings /></React.StrictMode>);

  expect(await screen.findByText('fallback-booking')).toBeInTheDocument();
  await new Promise(resolve => setTimeout(resolve, 40));
  expect(getStaffBookings).toHaveBeenCalledTimes(2);
});

test('authentication rejection does not trigger an unscoped legacy-list fallback', async () => {
  getStaffBookings.mockResolvedValue({ success: false, error: { code: 'FORBIDDEN', message: 'Staff access denied.' } });
  render(<Bookings />);

  expect(await screen.findByRole('alert')).toHaveTextContent('Staff access denied.');
  expect(getBookings).not.toHaveBeenCalled();
});

test('legacy fallback failures display their own network error, not an RPC deployment error', async () => {
  getStaffBookings.mockResolvedValue({ success: false, error: { code: 'RPC_UNAVAILABLE', message: 'Staff RPC unavailable' } });
  getBookings.mockResolvedValue({ success: false, error: { code: 'BACKEND_UNAVAILABLE', message: 'Backend could not be reached.' } });
  render(<Bookings />);

  expect(await screen.findByRole('alert')).toHaveTextContent('Backend could not be reached.');
});

test('does not refetch repeatedly when both booking list endpoints fail', async () => {
  getStaffBookings.mockResolvedValue({ success: false, error: { code: 'RPC_UNAVAILABLE', message: 'Staff RPC unavailable' } });
  getBookings.mockResolvedValue({ success: false, error: { message: 'Booking API unavailable' } });
  render(<React.StrictMode><Bookings /></React.StrictMode>);

  expect(await screen.findByRole('alert')).toHaveTextContent('Booking API unavailable');
  expect(getBookings).toHaveBeenCalledTimes(2);
  await new Promise(resolve => setTimeout(resolve, 40));
  expect(getStaffBookings).toHaveBeenCalledTimes(2);
});

test('empty authorized booking results render a legitimate empty state', async () => {
  getStaffBookings.mockResolvedValue({ success: true, data: [], meta: { total_count: 0 } });
  render(<Bookings />);

  expect(await screen.findByText('No bookings match these filters on this page.')).toBeInTheDocument();
});

test('staff can register walk-in customers with transactions disabled but cannot submit the booking', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: false, database_enabled: false, staff_rpcs_ready: true, customer_create_ready: true } });
  getVehicles.mockResolvedValue({ success: true, data: [{ vehicle_id: 'vehicle-1', brand: 'Toyota', model_name: 'Vios', plate_number: 'ABC-123', rental_rate_per_day: 2000 }] });
  require('../services/api').createBookingCustomer.mockResolvedValue({ success: true, data: { customer_id: 'new-customer', name: 'Walk-in June', auth_user_id: null } });
  render(<Bookings />);

  expect(await screen.findByText('booking-1')).toBeInTheDocument();
  expect(getStaffBookings).toHaveBeenCalled();
  expect(screen.getByRole('status')).toHaveTextContent('customer registration is controlled separately');

  await userEvent.click(screen.getByRole('tab', { name: 'Add Walk-in Booking' }));
  await userEvent.type(screen.getByRole('textbox', { name: 'Search existing customer' }), 'June');
  await waitFor(() => expect(require('../services/api').searchBookingCustomers).toHaveBeenCalledWith('June'));
  await userEvent.click(screen.getByRole('button', { name: 'New walk-in customer' }));
  expect(await screen.findByText(/registration is available\. Booking submission remains disabled/)).toBeInTheDocument();
  await userEvent.type(screen.getByLabelText('Customer name'), 'Walk-in June');
  await userEvent.type(screen.getByLabelText('Contact number'), '09170000000');
  const createCustomer = screen.getByRole('button', { name: 'Create and select customer' });
  expect(createCustomer).toBeEnabled();
  await userEvent.click(createCustomer);
  expect(await screen.findByText('Walk-in customer profile created and selected. It is not linked to a sign-in account.')).toBeInTheDocument();
  expect(require('../services/api').createBookingCustomer).toHaveBeenCalledWith({ name: 'Walk-in June', email: '', phone_number: '09170000000' });
  expect(screen.getByText('Selected customer: Walk-in June')).toBeInTheDocument();
  await userEvent.click(screen.getByRole('button', { name: 'Continue' }));
  await userEvent.selectOptions(screen.getByLabelText('Vehicle'), 'vehicle-1');
  fireEvent.change(screen.getByLabelText('Pickup date'), { target: { value: '2027-01-10' } });
  fireEvent.change(screen.getByLabelText('Return date'), { target: { value: '2027-01-11' } });
  await userEvent.click(screen.getByRole('button', { name: 'Review' }));
  expect(screen.getByRole('heading', { name: 'Review & Create' })).toBeInTheDocument();
  expect(screen.getByRole('button', { name: 'Create booking request' })).toBeDisabled();
  expect(require('../services/api').createStaffBooking).not.toHaveBeenCalled();
});

test('duplicate customer registration remains an error and does not select a customer', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: false, database_enabled: false, staff_rpcs_ready: true, customer_create_ready: true } });
  require('../services/api').createBookingCustomer.mockResolvedValue({
    success: false,
    error: { code: 'CUSTOMER_EXISTS', message: 'An active customer profile already uses this contact number. Search for and select that customer.' },
  });
  render(<Bookings />);
  await userEvent.click(await screen.findByRole('tab', { name: 'Add Walk-in Booking' }));
  await userEvent.click(screen.getByRole('button', { name: 'New walk-in customer' }));
  await userEvent.type(screen.getByLabelText('Customer name'), 'Walk-in June');
  await userEvent.type(screen.getByLabelText('Contact number'), '09170000000');
  await userEvent.click(screen.getByRole('button', { name: 'Create and select customer' }));

  expect(await screen.findByText(/already uses this contact number/)).toBeInTheDocument();
  expect(screen.queryByText(/Selected customer:/)).not.toBeInTheDocument();
  expect(screen.getByRole('button', { name: 'Continue' })).toBeDisabled();
});

test('switching tabs fetches each list view once and settles without repeat requests', async () => {
  render(<Bookings />);
  await screen.findByText('booking-1');
  getStaffBookings.mockClear();
  for (const label of ['Add Walk-in Booking', 'Confirmed Bookings', 'Currently Renting', 'Booking History', 'Booking Requests']) {
    await userEvent.click(screen.getByRole('tab', { name: label }));
    if (label !== 'Add Walk-in Booking') await waitFor(() => expect(getStaffBookings.mock.calls.length).toBeGreaterThan(0));
    const callsAtSettle = getStaffBookings.mock.calls.length;
    await new Promise(resolve => setTimeout(resolve, 30));
    expect(getStaffBookings).toHaveBeenCalledTimes(callsAtSettle);
    getStaffBookings.mockClear();
  }
});

test('restores the selected tab, filters, and offset after a page refresh', async () => {
  window.sessionStorage.setItem('gfleet-bookings-view', JSON.stringify({ tab: 'history', search: 'June', historyStatus: 'Cancelled', dateFrom: '2027-01-01', dateTo: '', customerFilter: '', vehicleFilter: '', page: 2 }));
  render(<Bookings />);
  expect(await screen.findByRole('tab', { name: 'Booking History' })).toHaveAttribute('aria-selected', 'true');
  await waitFor(() => expect(getStaffBookings).toHaveBeenCalledWith(expect.objectContaining({ status: 'Cancelled', search: 'June', offset: 100 })));
});

test('tab navigation maps confirmed bookings to Approved and supports keyboard focus', async () => {
  render(<Bookings />);
  const requests = await screen.findByRole('tab', { name: 'Booking Requests' });
  requests.focus();
  fireEvent.keyDown(requests, { key: 'ArrowRight' });
  const walkIn = screen.getByRole('tab', { name: 'Add Walk-in Booking' });
  await waitFor(() => expect(walkIn).toHaveAttribute('aria-selected', 'true'));
  fireEvent.keyDown(walkIn, { key: 'ArrowRight' });
  await waitFor(() => expect(screen.getByRole('tab', { name: 'Confirmed Bookings' })).toHaveAttribute('aria-selected', 'true'));
  expect(getStaffBookings).toHaveBeenCalledWith(expect.objectContaining({ status: 'Approved', offset: 0 }));
});

test('walk-in account creation and booking submission stay disabled until approved RPCs and switches are available', async () => {
  render(<Bookings />);
  await userEvent.click(await screen.findByRole('tab', { name: 'Add Walk-in Booking' }));
  await userEvent.click(screen.getByRole('button', { name: 'New walk-in customer' }));
  expect(await screen.findByText('Walk-in customer registration is unavailable because its staff-authorized database RPC is unavailable.')).toBeInTheDocument();
  expect(screen.getByRole('button', { name: 'Create and select customer' })).toBeDisabled();
  expect(screen.getByRole('button', { name: 'Continue' })).toBeDisabled();
});

test('staff can select a newly registered unlinked walk-in customer when its approved RPC is available', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true, customer_create_ready: true } });
  require('../services/api').createBookingCustomer.mockResolvedValue({ success: true, data: { customer_id: 'new-customer', name: 'Walk-in June', auth_user_id: null } });
  render(<Bookings />);
  await userEvent.click(await screen.findByRole('tab', { name: 'Add Walk-in Booking' }));
  await userEvent.click(screen.getByRole('button', { name: 'New walk-in customer' }));
  await userEvent.type(screen.getByLabelText('Customer name'), 'Walk-in June');
  await userEvent.type(screen.getByLabelText('Contact number'), '09170000000');
  await userEvent.click(screen.getByRole('button', { name: 'Create and select customer' }));
  expect(await screen.findByText('Walk-in customer profile created and selected. It is not linked to a sign-in account.')).toBeInTheDocument();
  expect(require('../services/api').createBookingCustomer).toHaveBeenCalledWith({ name: 'Walk-in June', email: '', phone_number: '09170000000' });
  expect(screen.getByRole('button', { name: 'Continue' })).toBeEnabled();
});

test('pagination sends bounded offset and preserves selected status', async () => {
  render(<Bookings />);
  await screen.findByText('booking-1');
  await userEvent.click(screen.getByRole('button', { name: 'Next' }));
  await waitFor(() => expect(getStaffBookings).toHaveBeenCalledWith(expect.objectContaining({ status: 'Pending', limit: 50, offset: 50 })));
});

test('pending approval requires confirmation, calls the transaction endpoint, and refreshes without changing the tab', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true } });
  const confirm = jest.spyOn(window, 'confirm').mockReturnValue(true);
  render(<Bookings />);
  await screen.findByText('booking-1');
  await userEvent.click(screen.getByRole('button', { name: 'View' }));
  await screen.findByText(/Extended details unavailable/);
  await userEvent.click(await screen.findByRole('button', { name: 'Approve' }));
  expect(confirm).toHaveBeenCalled();
  expect(require('../services/api').approveBooking).toHaveBeenCalledWith('booking-1');
  await waitFor(() => expect(getStaffBookings.mock.calls.length).toBeGreaterThan(1));
  expect(screen.getByRole('tab', { name: 'Booking Requests' })).toHaveAttribute('aria-selected', 'true');
});

test('availability conflict stays visible and keeps the pending request row unchanged', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true } });
  require('../services/api').approveBooking.mockResolvedValue({ success: false, error: { message: 'This vehicle is no longer available for the selected rental period.' } });
  jest.spyOn(window, 'confirm').mockReturnValue(true);
  render(<Bookings />);
  await screen.findByText('booking-1');
  await userEvent.click(screen.getByRole('button', { name: 'View' }));
  await screen.findByText(/Extended details unavailable/);
  await userEvent.click(await screen.findByRole('button', { name: 'Approve' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('This vehicle is no longer available for the selected rental period.');
  expect(screen.getAllByText('booking-1').length).toBeGreaterThan(0);
  expect(screen.getAllByText('Pending').length).toBeGreaterThan(0);
});

test('reject remains unavailable until a reason is entered', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true } });
  render(<Bookings />);
  await screen.findByText('booking-1');
  await userEvent.click(screen.getByRole('button', { name: 'View' }));
  await screen.findByText(/Extended details unavailable/);
  expect(await screen.findByRole('button', { name: 'Reject' })).toBeDisabled();
});

test('failed walk-in retry reuses the same idempotency key for unchanged details', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true } });
  getVehicles.mockResolvedValue({ success: true, data: [{ vehicle_id: 'vehicle-1', brand: 'Toyota', model_name: 'Vios', plate_number: 'ABC-123', rental_rate_per_day: 2000 }] });
  require('../services/api').createStaffBooking
    .mockResolvedValueOnce({ success: false, error: { message: 'Network error' } })
    .mockResolvedValueOnce({ success: true, data: { booking_id: 'booking-new' } });
  render(<Bookings />);
  await userEvent.click(await screen.findByRole('tab', { name: 'Add Walk-in Booking' }));
  await userEvent.type(screen.getByRole('textbox', { name: 'Search existing customer' }), 'June');
  await userEvent.click(await screen.findByRole('button', { name: /June Santos/ }));
  await userEvent.click(screen.getByRole('button', { name: 'Continue' }));
  await userEvent.selectOptions(screen.getByLabelText('Vehicle'), 'vehicle-1');
  fireEvent.change(screen.getByLabelText('Pickup date'), { target: { value: '2027-01-10' } });
  fireEvent.change(screen.getByLabelText('Return date'), { target: { value: '2027-01-11' } });
  await userEvent.click(screen.getByRole('button', { name: 'Review' }));
  await userEvent.click(screen.getByRole('button', { name: 'Create booking request' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Network error');
  await userEvent.click(screen.getByRole('button', { name: 'Create booking request' }));
  await waitFor(() => expect(require('../services/api').createStaffBooking).toHaveBeenCalledTimes(2));
  expect(require('../services/api').createStaffBooking.mock.calls[0][1]).toBe(require('../services/api').createStaffBooking.mock.calls[1][1]);
});

test('completed bookings expose no transition actions', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true } });
  getStaffBookings.mockResolvedValue({ success: true, data: [{ booking_id: 'booking-1', customer_id: 'customer-1', vehicle_id: 'vehicle-1', booking_status: 'Completed' }], meta: { total_count: 1 } });
  render(<Bookings />);
  await userEvent.click(await screen.findByRole('tab', { name: 'Booking History' }));
  await userEvent.click(await screen.findByRole('button', { name: 'View' }));
  await screen.findByText(/Extended details unavailable/);
  expect(await screen.findByRole('dialog', { name: 'booking-1' })).toBeInTheDocument();
  expect(screen.queryByRole('button', { name: 'Approve' })).not.toBeInTheDocument();
  expect(screen.queryByRole('button', { name: 'Record return' })).not.toBeInTheDocument();
});

test('confirmed booking has a Set Geofence action and pickup stays disabled until an assignment is ready', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true, geofence_enabled: true } });
  getStaffBookings.mockResolvedValue({ success: true, data: [{ booking_id: 'booking-1', customer_id: 'customer-1', vehicle_id: 'vehicle-1', booking_status: 'Approved', start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00', total_amount: 2000 }], meta: { total_count: 1 } });
  await act(async () => { render(<Bookings />); });
  await userEvent.click(await screen.findByRole('tab', { name: 'Confirmed Bookings' }));
  const setGeofence = await screen.findByRole('button', { name: 'Set Geofence' });
  await act(async () => { await userEvent.click(setGeofence); await Promise.resolve(); });
  await screen.findByText(/Extended details unavailable/);
  expect(await screen.findByText('Geofence Not Set')).toBeInTheDocument();
  expect(await screen.findByRole('button', { name: 'Record pickup' })).toBeDisabled();
  expect(require('../services/api').getBookingGeofenceAssignment).toHaveBeenCalledWith('booking-1');
});

test('an approved booking with a saved assignment can record pickup', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true, geofence_enabled: true } });
  getStaffBookings.mockResolvedValue({ success: true, data: [{ booking_id: 'booking-1', customer_id: 'customer-1', vehicle_id: 'vehicle-1', booking_status: 'Approved' }], meta: { total_count: 1 } });
  require('../services/api').getBookingGeofenceAssignment.mockResolvedValue({ success: true, data: { assignment_status: 'ready', area_name: 'Bukidnon' } });
  await act(async () => { render(<Bookings />); });
  await userEvent.click(await screen.findByRole('tab', { name: 'Confirmed Bookings' }));
  const view = await screen.findByRole('button', { name: 'View' });
  await act(async () => { await userEvent.click(view); await Promise.resolve(); });
  await screen.findByText(/Extended details unavailable/);
  expect(await screen.findByText('Geofence Ready')).toBeInTheDocument();
  expect(await screen.findByRole('button', { name: 'Record pickup' })).toBeEnabled();
});

test('approved booking pickup remains available when booking geofencing is disabled', async () => {
  getBookingEngineStatus.mockResolvedValue({ success: true, data: { node_enabled: true, database_enabled: true, staff_rpcs_ready: true, geofence_enabled: false } });
  getStaffBookings.mockResolvedValue({ success: true, data: [{ booking_id: 'booking-1', customer_id: 'customer-1', vehicle_id: 'vehicle-1', booking_status: 'Approved' }], meta: { total_count: 1 } });
  require('../services/api').pickupBooking.mockResolvedValue({ success: true, data: {} });
  const priorConfirm = window.confirm;
  window.confirm = jest.fn(() => true);
  try {
    await act(async () => { render(<Bookings />); });
    await userEvent.click(await screen.findByRole('tab', { name: 'Confirmed Bookings' }));
    await userEvent.click(await screen.findByRole('button', { name: 'View' }));
    const pickup = await screen.findByRole('button', { name: 'Record pickup' });
    expect(pickup).toBeEnabled();
    await userEvent.click(pickup);
    await waitFor(() => expect(require('../services/api').pickupBooking).toHaveBeenCalledWith('booking-1'));
  } finally { window.confirm = priorConfirm; }
});

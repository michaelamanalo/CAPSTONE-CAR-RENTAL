import { createStaffBooking, getStaffBookings, approveBooking } from './api';
import { normalizeBooking } from './normalize';

afterEach(() => jest.restoreAllMocks());

test('staff booking requests use the scoped list route and page controls', async () => {
  const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue({ ok: true, json: async () => ({ success: true, data: [], meta: { total_count: 0 } }) });
  await getStaffBookings({ limit: 500, offset: 50, status: 'Active', search: 'June' });
  expect(fetchMock.mock.calls[0][0]).toContain('/api/staff/bookings?');
  expect(fetchMock.mock.calls[0][0]).toContain('offset=50');
  expect(fetchMock.mock.calls[0][0]).toContain('limit=100');
  expect(fetchMock.mock.calls[0][0]).toContain('status=Active');
});

test('staff creation forwards only allowed booking fields and idempotency header', async () => {
  const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue({ ok: true, json: async () => ({ success: true, data: {} }) });
  await createStaffBooking({ customer_id: 'customer-1', vehicle_id: 'vehicle-1', start_date: '2027-02-01T09:00:00', end_date: '2027-02-02T09:00:00', total_amount: 1, booking_status: 'Active' }, 'retry-key-0001');
  const [, options] = fetchMock.mock.calls[0];
  expect(options.headers['Idempotency-Key']).toBe('retry-key-0001');
  expect(JSON.parse(options.body)).toEqual({ customer_id: 'customer-1', vehicle_id: 'vehicle-1', start_date: '2027-02-01T09:00:00', end_date: '2027-02-02T09:00:00' });
});

test('named action helper posts to the existing transaction route', async () => {
  const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue({ ok: true, json: async () => ({ success: true, data: {} }) });
  await approveBooking('booking-1');
  expect(fetchMock.mock.calls[0][0]).toBe('/api/bookings/booking-1/approve');
  expect(fetchMock.mock.calls[0][1].method).toBe('POST');
});

test('booking normalization never invents a renter identity or optional transaction fields', () => {
  expect(normalizeBooking({ booking_id: 'b1', customer_id: 'c1', booking_status: 'Pending' })).toMatchObject({
    customer: 'Customer details unavailable', actualPickupAt: null, actualReturnAt: null, statusHistory: [],
  });
});

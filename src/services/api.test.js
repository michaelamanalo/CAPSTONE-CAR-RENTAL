import { getStaffBookings } from './api';
import { isDemoMode } from './demoMode';
import { supabase } from './supabaseClient';

jest.mock('./demoMode', () => ({ isDemoMode: false }));
jest.mock('./supabaseClient', () => ({
  supabase: { auth: { getSession: jest.fn() } },
}));

const response = (status, body) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
});

beforeEach(() => {
  supabase.auth.getSession.mockResolvedValue({
    data: { session: { access_token: 'staff-access-token' } },
    error: null,
  });
});

afterEach(() => {
  jest.restoreAllMocks();
  jest.clearAllMocks();
});

test('demo mode is off and authenticated staff booking reads forward the Supabase session', async () => {
  const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue(response(200, {
    success: true, data: [{ booking_id: 'staging-booking' }], meta: { total_count: 1 },
  }));

  const result = await getStaffBookings({ status: 'Pending' });

  expect(isDemoMode).toBe(false);
  expect(result).toMatchObject({ success: true, data: [{ booking_id: 'staging-booking' }] });
  expect(fetchMock).toHaveBeenCalledWith(
    expect.stringContaining('/api/staff/bookings?'),
    { headers: { Authorization: 'Bearer staff-access-token' } },
  );
});

test('Supabase session retrieval failure is not misreported as a backend network error', async () => {
  const fetchMock = jest.spyOn(global, 'fetch');
  supabase.auth.getSession.mockRejectedValue(new Error('session storage unavailable'));

  const result = await getStaffBookings();

  expect(result.error.code).toBe('SESSION_UNAVAILABLE');
  expect(fetchMock).not.toHaveBeenCalled();
});

test('missing or expired authentication preserves the backend authorization response', async () => {
  const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue(response(401, {
    success: false, error: { code: 'UNAUTHENTICATED', message: 'A valid bearer access token is required.' },
  }));
  supabase.auth.getSession.mockResolvedValue({ data: { session: null }, error: null });

  const result = await getStaffBookings();

  expect(result.error.code).toBe('UNAUTHENTICATED');
  expect(fetchMock.mock.calls[0][1].headers).toEqual({});
});

test('staff authorization rejection remains distinct from authentication failure', async () => {
  jest.spyOn(global, 'fetch').mockResolvedValue(response(403, {
    success: false, error: { code: 'FORBIDDEN', message: 'You do not have permission to access this resource.' },
  }));

  const result = await getStaffBookings();

  expect(result.error.code).toBe('FORBIDDEN');
});

test('backend connection failure is distinct from an unavailable booking RPC', async () => {
  jest.spyOn(global, 'fetch').mockRejectedValue(new TypeError('connection refused'));

  const result = await getStaffBookings();

  expect(result.error.code).toBe('BACKEND_UNAVAILABLE');
});

test('an empty booking list is a successful response, not an unavailable state', async () => {
  jest.spyOn(global, 'fetch').mockResolvedValue(response(200, { success: true, data: [], meta: { total_count: 0 } }));

  const result = await getStaffBookings();

  expect(result).toMatchObject({ success: true, data: [], meta: { total_count: 0 } });
});

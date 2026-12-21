import { supabase } from './supabaseClient';
import { isDemoMode } from './demoMode';
import { getDemoFleetLocations, getDemoRows } from './demoStore';

function demoResult(tableName) {
  return { success: true, data: getDemoRows(tableName) };
}

export async function ping() {
  return requestJson('/api/health', undefined, false);
}

export async function getDatabaseTables() {
  return { status: 'error', tables: [], message: 'The unrestricted table explorer has been retired. Use the authorized resource pages.' };
}

export async function queryVehicles() {
  return { status: 'error', rows: [], message: 'Arbitrary vehicle queries are no longer available.' };
}

export async function getVehicles() {
  if (isDemoMode) return demoResult('VEHICLE');
  return requestJson('/api/vehicles');
}

export async function getBookings({ limit = 100, offset = 0, status } = {}) {
  if (isDemoMode) return demoResult('BOOKINGS');
  const params = new URLSearchParams({ limit: String(Math.min(100, Math.max(1, limit))), offset: String(Math.max(0, offset)) });
  if (status) params.set('status', status);
  return requestJson(`/api/bookings?${params.toString()}`);
}

function queryString(filters = {}) {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(filters)) if (value !== undefined && value !== null && value !== '') params.set(key, String(value));
  return params.toString();
}

export function getStaffBookings(filters = {}) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Staff booking data is unavailable in demo mode.' }, data: [] });
  const limit = Math.min(100, Math.max(1, Number(filters.limit) || 50));
  const offset = Math.max(0, Number(filters.offset) || 0);
  return requestJson(`/api/staff/bookings?${queryString({ ...filters, limit, offset })}`);
}

export function getStaffBookingDetails(id) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Booking details are unavailable in demo mode.' }, data: null });
  return requestJson(`/api/staff/bookings/${encodeURIComponent(id)}`);
}

export function searchBookingGeofenceBoundaries(query) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Boundary search is unavailable in demo mode.' } });
  return requestJson(`/api/geofence-boundaries/search?${queryString({ q: query })}`);
}

export function getBookingGeofenceAssignment(id) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Booking geofences are unavailable in demo mode.' } });
  return requestJson(`/api/bookings/${encodeURIComponent(id)}/geofence-assignment`);
}

export function assignBookingGeofence(id, assignment) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Booking geofences cannot be changed in demo mode.' } });
  return requestJsonWithOptions(`/api/bookings/${encodeURIComponent(id)}/geofence-assignment`, { method: 'POST', body: assignment });
}

export function getBookingRouteHistory(id, { limit = 500, offset = 0 } = {}) {
  if (isDemoMode) return Promise.resolve({ success: true, data: { points: [], total_count: 0, has_more: false, source: 'Demo records have no GPS history.' } });
  return requestJson(`/api/bookings/${encodeURIComponent(id)}/route-history?${queryString({ limit, offset })}`);
}

export function searchBookingCustomers(search) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Customer lookup is unavailable in demo mode.' }, data: [] });
  return requestJson(`/api/staff/customers?${queryString({ search })}`);
}

export function createBookingCustomer({ name, email, phone_number }) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Customer records cannot be created in demo mode.' }, data: null });
  return requestJsonWithOptions('/api/staff/customers', { method: 'POST', body: { name, email: email || null, phone_number: phone_number || null } });
}

export function getBookingEngineStatus() {
  if (isDemoMode) return Promise.resolve({ success: true, data: { node_enabled: false, database_enabled: false, staff_rpcs_ready: false, customer_create_ready: false } });
  return requestJson('/api/booking-engine/status');
}

export function createStaffBooking(payload, idempotencyKey) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Bookings cannot be created in demo mode.' }, data: null });
  const body = { customer_id: payload.customer_id, vehicle_id: payload.vehicle_id, start_date: payload.start_date, end_date: payload.end_date };
  return requestJsonWithOptions('/api/staff/bookings', { method: 'POST', headers: { 'Idempotency-Key': idempotencyKey }, body });
}

export function getVehicleAvailability(vehicleId, startDate, endDate) {
  const params = queryString({ start_date: startDate, end_date: endDate });
  return requestJson(`/api/vehicles/${encodeURIComponent(vehicleId)}/availability?${params}`);
}

function bookingAction(id, action, body) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_READ_ONLY', message: 'Booking changes are unavailable in demo mode.' }, data: null });
  return requestJsonWithOptions(`/api/bookings/${encodeURIComponent(id)}/${action}`, { method: 'POST', body: body || {} });
}

export const approveBooking = id => bookingAction(id, 'approve');
export const rejectBooking = (id, reason) => bookingAction(id, 'reject', { reason });
export const cancelBooking = (id, reason) => bookingAction(id, 'cancel', reason ? { reason } : {});
export const pickupBooking = id => bookingAction(id, 'pickup');
export const returnBooking = id => bookingAction(id, 'return');

export async function getFleetLocations() {
  if (isDemoMode) return { success: true, data: getDemoFleetLocations() };
  return requestJson('/api/fleet/locations');
}

export async function getAlerts() {
  if (isDemoMode) return demoResult('EMERGENCY_ALERTS');
  return requestJson('/api/alerts?limit=100');
}

export function acknowledgeGeofenceIncident(alertId) {
  if (isDemoMode) return Promise.resolve({ success: false, error: { code: 'DEMO_ONLY', message: 'Demo incidents are session-only.' } });
  return requestJsonWithOptions(`/api/geofence-incidents/${encodeURIComponent(alertId)}/acknowledge`, { method: 'POST', body: {} });
}

export async function getStaff() {
  if (isDemoMode) return demoResult('USERS');
  return requestJson('/api/staff');
}

export async function verifyAccess(accessToken) {
  if (isDemoMode) return { status: 'authorized', role: 'admin' };
  const result = await requestJson('/api/session', accessToken);
  if (!result.success) {
    const status = result.error?.code === 'UNAUTHENTICATED' ? 'unauthorized' : result.error?.code === 'FORBIDDEN' ? 'forbidden' : 'error';
    return { status, message: result.error?.message };
  }
  return { status: 'authorized', role: result.data?.role };
}

async function requestJson(path, suppliedToken, authenticated = true) {
  let accessToken = suppliedToken;
  if (authenticated && accessToken === undefined && supabase) {
    try {
      const { data, error } = await supabase.auth.getSession();
      if (error) {
        return { success: false, error: { code: 'SESSION_UNAVAILABLE', message: 'Your Supabase session could not be restored. Please sign in again.' }, data: [] };
      }
      accessToken = data.session?.access_token;
    } catch {
      return { success: false, error: { code: 'SESSION_UNAVAILABLE', message: 'Your Supabase session could not be restored. Please sign in again.' }, data: [] };
    }
  }

  let response;
  try {
    const headers = accessToken ? { Authorization: `Bearer ${accessToken}` } : {};
    response = await fetch(path, { headers });
  } catch {
    return { success: false, error: { code: 'BACKEND_UNAVAILABLE', message: 'The backend API could not be reached. Check that the API server and development proxy are running.' }, data: [] };
  }

  let body;
  try {
    body = await response.json();
  } catch {
    return { success: false, error: { code: 'INVALID_RESPONSE', message: 'The backend returned an unreadable response. Check the API URL and development proxy.' }, data: [] };
  }
  if (response.ok) return body;
  return {
    success: false,
    error: body.error || {
      code: response.status === 401 ? 'UNAUTHENTICATED' : response.status === 403 ? 'FORBIDDEN' : 'REQUEST_FAILED',
      message: response.status === 401 ? 'Authentication is required or the session has expired. Please sign in again.'
        : response.status === 403 ? 'Your account does not have permission to access this resource.'
          : `Request failed (${response.status}).`,
    },
    data: [],
  };
}

async function requestJsonWithOptions(path, options = {}) {
  let accessToken;
  if (supabase) {
    try {
      const { data, error } = await supabase.auth.getSession();
      if (error) {
        return { success: false, error: { code: 'SESSION_UNAVAILABLE', message: 'Your Supabase session could not be restored. Please sign in again.' }, data: null };
      }
      accessToken = data.session?.access_token;
    } catch {
      return { success: false, error: { code: 'SESSION_UNAVAILABLE', message: 'Your Supabase session could not be restored. Please sign in again.' }, data: null };
    }
  }

  const headers = {
    ...(options.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
    ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
    ...(options.headers || {}),
  };
  let response;
  try {
    response = await fetch(path, {
      ...options,
      headers,
      ...(options.body !== undefined ? { body: JSON.stringify(options.body) } : {}),
    });
  } catch {
    return { success: false, error: { code: 'BACKEND_UNAVAILABLE', message: 'The backend API could not be reached. Check that the API server and development proxy are running.' }, data: null };
  }

  let body;
  try {
    body = await response.json();
  } catch {
    return { success: false, error: { code: 'INVALID_RESPONSE', message: 'The backend returned an unreadable response. Check the API URL and development proxy.' }, data: null };
  }
  if (response.ok && body?.success === true) return body;
  return {
    success: false,
    error: body?.error || {
      code: response.status === 401 ? 'UNAUTHENTICATED' : response.status === 403 ? 'FORBIDDEN' : 'REQUEST_FAILED',
      message: response.status === 401 ? 'Authentication is required or the session has expired. Please sign in again.'
        : response.status === 403 ? 'Your account does not have permission to access this resource.'
          : `Request failed (${response.status}).`,
    },
    data: null,
  };
}

// Real geofence assignments are always fetched from the authenticated API. A
// failed request is returned to the caller and is never replaced with demo data.
export function getGeofences(vehicleId) {
  return requestJson(`/api/geofences?vehicle_id=${encodeURIComponent(vehicleId)}`);
}

export function createGeofence({ vehicleId, name, geometry, description = null, active = true }) {
  return requestJsonWithOptions('/api/geofences', {
    method: 'POST', body: { vehicle_id: vehicleId, name, geometry, description, active },
  });
}

export function updateGeofence({ id, name, geometry, description = null, active = true }) {
  return requestJsonWithOptions(`/api/geofences/${encodeURIComponent(id)}`, {
    method: 'PUT', body: { name, geometry, description, active },
  });
}

export function archiveGeofence(id) {
  return requestJsonWithOptions(`/api/geofences/${encodeURIComponent(id)}/archive`, { method: 'POST', body: {} });
}

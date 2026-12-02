const http = require('http');
const path = require('path');
const fs = require('fs');

const ADMIN_ROLES = new Set(['admin', 'staff']);
const VEHICLE_FIELDS = 'vehicle_id,plate_number,model_name,brand,vehicle_type,rental_rate_per_day,status,tracker_device_id,model_year,description,image_url,is_active,updated_at';
const VEHICLE_RESPONSE_FIELDS = new Set(VEHICLE_FIELDS.split(','));
const BOOKING_FIELDS = 'booking_id,customer_id,vehicle_id,start_date,end_date,total_amount,booking_status,created_at';
const BOOKING_RESPONSE_FIELDS = new Set(BOOKING_FIELDS.split(','));
const ALERT_FIELDS = 'alert_id,booking_id,vehicle_id,alert_type,latitude,longitude,severity_g_force,status,timestamp,reported_by,acknowledged_by,acknowledged_at,resolved_at,description,resolution_notes,updated_at';
const ALERT_RESPONSE_FIELDS = new Set(ALERT_FIELDS.split(','));
const TELEMETRY_RESPONSE_FIELDS = new Set(['vehicle_id', 'latitude', 'longitude', 'speed', 'timestamp']);
const { GeofenceSimulator } = require('./server/geofence/simulator.cjs');

function decodeJwtRole(value) {
  const parts = String(value || '').split('.');
  if (parts.length !== 3) return null;
  try {
    const payload = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(Buffer.from(payload, 'base64').toString('utf8')).role || null;
  } catch {
    return null;
  }
}

function resolveSupabaseConfig(env) {
  const supabaseUrl = String(env.SUPABASE_URL || '').trim().replace(/\/+$/, '');
  const publishableKey = String(env.SUPABASE_PUBLISHABLE_KEY || '').trim();
  const anonKey = String(env.SUPABASE_ANON_KEY || '').trim();
  const apiKey = publishableKey || anonKey;
  const apiKeyKind = publishableKey ? 'publishable' : (anonKey ? 'legacy-anon' : null);

  if (publishableKey && !publishableKey.startsWith('sb_publishable_')) {
    return { supabaseUrl, apiKey: '', apiKeyKind: null, valid: false };
  }
  if (apiKey.startsWith('sb_secret_') || decodeJwtRole(apiKey) === 'service_role') {
    return { supabaseUrl, apiKey: '', apiKeyKind: null, valid: false };
  }

  if (String(env.GFLEET_ENV || '').toLowerCase() === 'staging') {
    const expectedRef = String(env.GFLEET_STAGING_PROJECT_REF || '').trim();
    try {
      const parsedUrl = new URL(supabaseUrl);
      if (!expectedRef || parsedUrl.protocol !== 'https:' || parsedUrl.hostname !== `${expectedRef}.supabase.co`) {
        return { supabaseUrl, apiKey: '', apiKeyKind: null, valid: false };
      }
    } catch {
      return { supabaseUrl, apiKey: '', apiKeyKind: null, valid: false };
    }
  }

  return { supabaseUrl, apiKey, apiKeyKind, valid: Boolean(supabaseUrl && apiKey) };
}

function getEnvironmentFile(environment) {
  const mode = String(environment || '').toLowerCase();
  if (!mode || mode === 'production') return '.env.server';
  if (mode === 'staging') return '.env.staging.local';
  throw new Error('GFLEET_ENV must be either staging or production.');
}

function isolateStagingEnvironment(stagingFileEnv) {
  // Staging receives only values parsed from its dedicated file. Do not copy
  // process.env here: it may contain unrelated or production-only credentials.
  return { ...stagingFileEnv };
}
const BOOKING_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const BOOKING_TIME = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?$/;
const BOOKING_RPC_FIELDS = new Set(BOOKING_FIELDS.split(','));
const BOOKING_RPC_ERRORS = new Map([
  ['GFLEET_BOOKING_DISABLED', [503, 'BOOKING_ENGINE_DISABLED', 'Booking operations are not enabled.']],
  ['GFLEET_UNAUTHENTICATED', [401, 'UNAUTHENTICATED', 'A valid bearer access token is required.']],
  ['GFLEET_FORBIDDEN', [403, 'FORBIDDEN', 'You do not have permission to perform this booking operation.']],
  ['GFLEET_BOOKING_NOT_FOUND', [404, 'BOOKING_NOT_FOUND', 'The booking was not found.']],
  ['GFLEET_VEHICLE_UNAVAILABLE', [409, 'VEHICLE_UNAVAILABLE', 'The vehicle is not available for the requested dates.']],
  ['GFLEET_BOOKING_UNAVAILABLE', [409, 'BOOKING_UNAVAILABLE', 'The vehicle is not available for the requested dates.']],
  ['GFLEET_BOOKING_CONFLICT', [409, 'BOOKING_CONFLICT', 'The booking request conflicts with an existing request.']],
  ['GFLEET_INVALID_TRANSITION', [409, 'INVALID_TRANSITION', 'The booking cannot be changed from its current state.']],
  ['GFLEET_IDEMPOTENCY_KEY_REUSED', [409, 'IDEMPOTENCY_KEY_REUSED', 'The request key was already used for different booking details.']],
  ['GFLEET_INVALID_BOOKING_INPUT', [400, 'INVALID_BODY', 'The booking request is invalid.']],
  ['GFLEET_INVALID_REASON', [400, 'INVALID_REASON', 'A valid reason is required.']],
]);

class ApiError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

function json(response, status, body) {
  response.writeHead(status, {
    'Cache-Control': 'no-store',
    'Content-Type': 'application/json; charset=utf-8',
    'X-Content-Type-Options': 'nosniff',
  });
  response.end(JSON.stringify(body));
}

function success(data, meta = {}) {
  return { success: true, data, meta };
}

function failure(error) {
  const status = error instanceof ApiError ? error.status : 502;
  const code = error instanceof ApiError ? error.code : 'UPSTREAM_FAILURE';
  const message = error instanceof ApiError
    ? error.message
    : 'The requested data is temporarily unavailable.';
  return { status, body: { success: false, error: { code, message } } };
}

function pickFields(row, allowed) {
  return Object.fromEntries(Object.entries(row || {}).filter(([key]) => allowed.has(key)));
}

function validatePage(url) {
  const rawLimit = url.searchParams.get('limit') || '50';
  const rawOffset = url.searchParams.get('offset') || '0';
  if (!/^\d+$/.test(rawLimit) || !/^\d+$/.test(rawOffset)) {
    throw new ApiError(400, 'INVALID_QUERY', 'Limit and offset must be non-negative integers.');
  }
  const limit = Number(rawLimit);
  const offset = Number(rawOffset);
  if (limit < 1 || limit > 100 || !Number.isSafeInteger(offset)) {
    throw new ApiError(400, 'INVALID_QUERY', 'Limit must be between 1 and 100 and offset must be a safe integer.');
  }
  return { limit, offset };
}

function validManilaTimestamp(value) {
  if (typeof value !== 'string') return false;
  const match = BOOKING_TIME.exec(value);
  if (!match) return false;
  const [, yearText, monthText, dayText, hourText, minuteText, secondText, fraction = ''] = match;
  const year = Number(yearText);
  const month = Number(monthText);
  const day = Number(dayText);
  const hour = Number(hourText);
  const minute = Number(minuteText);
  const second = Number(secondText);
  if (year < 1000 || month < 1 || month > 12 || day < 1 || hour > 23 || minute > 59 || second > 59) return false;
  const date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day
    && Number.isSafeInteger(Number(fraction.padEnd(6, '0')));
}

function validBookingInterval(start, end) {
  if (!validManilaTimestamp(start) || !validManilaTimestamp(end)) return false;
  const instant = (value) => {
    const parts = BOOKING_TIME.exec(value);
    const [, year, month, day, hour, minute, second, fraction = ''] = parts;
    const wholeSeconds = Date.UTC(Number(year), Number(month) - 1, Number(day), Number(hour), Number(minute), Number(second)) / 1000;
    return BigInt(wholeSeconds) * 1_000_000n + BigInt(fraction.padEnd(6, '0') || '0');
  };
  return instant(end) - instant(start) >= 86_400_000_000n;
}

function bookingProjection(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  return pickFields(value, BOOKING_RPC_FIELDS);
}

function bookingRpcError(errorBody, httpStatus) {
  const rawCode = String(errorBody?.code || '');
  const rawMessage = String(errorBody?.message || '');
  if (rawCode === '23P01') {
    return new ApiError(409, 'BOOKING_UNAVAILABLE', 'The vehicle is not available for the requested dates.');
  }
  const safe = BOOKING_RPC_ERRORS.get(rawMessage) || BOOKING_RPC_ERRORS.get(rawCode);
  if (safe) return new ApiError(...safe);
  if (httpStatus === 401 || httpStatus === 403) {
    return new ApiError(httpStatus, httpStatus === 401 ? 'UNAUTHENTICATED' : 'FORBIDDEN',
      httpStatus === 401 ? 'A valid bearer access token is required.' : 'You do not have permission to perform this booking operation.');
  }
  return new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
}

function createApiServer({ env = process.env, fetchImpl = fetch } = {}) {
  // Resolve URL and key from the same injected environment. Staging mode also
  // binds the URL to the explicitly configured staging project ref.
  const supabaseConfig = resolveSupabaseConfig(env);
  const { supabaseUrl, apiKey } = supabaseConfig;
  const bookingEngineEnabled = String(env.BOOKING_ENGINE_ENABLED || '').toLowerCase() === 'true';
  const geofenceSimulatorEnabled = String(env.GFLEET_GEOFENCE_SIMULATION_ENABLED || '').toLowerCase() === 'true'
    && ['development', 'staging'].includes(String(env.GFLEET_ENV || '').toLowerCase())
    && String(env.NODE_ENV || '').toLowerCase() !== 'production';
  const geofenceSimulator = new GeofenceSimulator();

  function requireConfig() {
    if (!supabaseConfig.valid) {
      throw new ApiError(503, 'SERVICE_UNAVAILABLE', 'The API is not configured for Supabase access.');
    }
  }

  async function rest(pathname, params, accessToken) {
    requireConfig();
    let response;
    try {
      response = await fetchImpl(`${supabaseUrl}/rest/v1/${pathname}?${params}`, {
        headers: {
          apikey: apiKey,
          Authorization: `Bearer ${accessToken}`,
          Accept: 'application/json',
        },
      });
    } catch {
      throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
    }
    if (!response.ok) throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
    try { return await response.json(); } catch {
      throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
    }
  }

  async function bookingRpc(name, body, identity) {
    requireConfig();
    let response;
    try {
      response = await fetchImpl(`${supabaseUrl}/rest/v1/rpc/${name}`, {
        method: 'POST',
        headers: {
          apikey: apiKey,
          Authorization: `Bearer ${identity.accessToken}`,
          Accept: 'application/json',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(body),
      });
    } catch {
      throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
    }
    let payload;
    try { payload = await response.json(); } catch {
      if (!response.ok) throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
      throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
    }
    if (!response.ok) throw bookingRpcError(payload, response.status);
    return payload;
  }

  async function readJsonBody(request, { allowEmpty = false } = {}) {
    const contentType = String(request.headers['content-type'] || '').toLowerCase();
    if (!allowEmpty && !contentType.startsWith('application/json')) {
      throw new ApiError(400, 'INVALID_BODY', 'A JSON request body is required.');
    }
    const chunks = [];
    let size = 0;
    for await (const chunk of request) {
      size += chunk.length;
      if (size > 8192) throw new ApiError(413, 'BODY_TOO_LARGE', 'The request body is too large.');
      chunks.push(chunk);
    }
    if (size === 0 && allowEmpty) return {};
    if (size === 0) throw new ApiError(400, 'INVALID_BODY', 'A JSON request body is required.');
    try {
      const parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) throw new Error('invalid object');
      return parsed;
    } catch {
      throw new ApiError(400, 'INVALID_BODY', 'The JSON request body is invalid.');
    }
  }

  async function authenticate(request) {
    const auth = request.headers.authorization || '';
    const match = /^Bearer ([A-Za-z0-9._~-]+)$/i.exec(auth);
    if (!match) throw new ApiError(401, 'UNAUTHENTICATED', 'A valid bearer access token is required.');
    requireConfig();
    let response;
    try {
      response = await fetchImpl(supabaseUrl + '/auth/v1/user', {
        headers: { apikey: apiKey, Authorization: 'Bearer ' + match[1] },
      });
    } catch {
      throw new ApiError(503, 'AUTH_UNAVAILABLE', 'Authentication could not be verified.');
    }
    if (response.status === 401 || response.status === 403) {
      throw new ApiError(401, 'UNAUTHENTICATED', 'The access token is invalid or expired.');
    }
    if (!response.ok) throw new ApiError(503, 'AUTH_UNAVAILABLE', 'Authentication could not be verified.');
    let authUser;
    try { authUser = await response.json(); } catch {
      throw new ApiError(503, 'AUTH_UNAVAILABLE', 'Authentication could not be verified.');
    }
    if (!authUser?.id || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(authUser.id)) {
      throw new ApiError(401, 'UNAUTHENTICATED', 'The access token is invalid or expired.');
    }
    const profileParams = new URLSearchParams({
      select: 'user_id,auth_user_id,role,is_active',
      auth_user_id: 'eq.' + authUser.id,
      limit: '2',
    });
    const profiles = await rest('USERS', profileParams.toString(), match[1]);
    if (!Array.isArray(profiles) || profiles.length !== 1
      || String(profiles[0]?.auth_user_id || '').toLowerCase() !== authUser.id.toLowerCase()) {
      throw new ApiError(403, 'FORBIDDEN', 'This account does not have one securely linked profile.');
    }
    const profile = profiles[0];
    if (profile.is_active !== true) {
      throw new ApiError(403, 'FORBIDDEN', 'This account is disabled.');
    }
    const role = String(profile.role || '').trim().toLowerCase();
    if (!['admin', 'staff', 'customer'].includes(role)) {
      throw new ApiError(403, 'FORBIDDEN', 'This account does not have an authorized role.');
    }
    return { id: profile.user_id, authUserId: authUser.id, role, accessToken: match[1] };
  }
  function requireStaff(identity) {
    if (!ADMIN_ROLES.has(identity.role)) throw new ApiError(403, 'FORBIDDEN', 'You do not have permission to access this resource.');
    return identity;
  }

  function requireAdmin(identity) {
    if (identity.role !== 'admin') throw new ApiError(403, 'FORBIDDEN', 'You do not have permission to access this resource.');
    return identity;
  }

  async function rows(table, params, identity) {
    const data = await rest(table, params.toString(), identity.accessToken);
    if (!Array.isArray(data)) throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
    return data;
  }

  const server = http.createServer(async (request, response) => {
    const url = new URL(request.url, 'http://localhost');
    const actionMatch = /^\/api\/bookings\/([0-9a-f-]+)\/(approve|reject|cancel|pickup|return)$/.exec(url.pathname);
    const availabilityMatch = /^\/api\/vehicles\/([0-9a-f-]+)\/availability$/.exec(url.pathname);
    const isGeofenceSimulator = url.pathname.startsWith('/api/geofence-simulator');
    const isGeofenceSimulatorMethod = (url.pathname === '/api/geofence-simulator/state' && request.method === 'GET')
      || (['/api/geofence-simulator/configure', '/api/geofence-simulator/step', '/api/geofence-simulator/reset'].includes(url.pathname) && request.method === 'POST');
    const isBookingMutation = (url.pathname === '/api/bookings' && request.method === 'POST')
      || (Boolean(actionMatch) && request.method === 'POST');
    const isBookingAvailability = Boolean(availabilityMatch) && request.method === 'GET';
    if (request.method !== 'GET' && !isBookingMutation && !(isGeofenceSimulator && isGeofenceSimulatorMethod)) {
      const result = failure(new ApiError(405, 'METHOD_NOT_ALLOWED', 'Method not allowed.'));
      json(response, result.status, result.body);
      return;
    }
    try {
      if (isGeofenceSimulator) {
        if (!geofenceSimulatorEnabled) throw new ApiError(404, 'NOT_FOUND', 'Not found.');
        if (!isGeofenceSimulatorMethod) throw new ApiError(405, 'METHOD_NOT_ALLOWED', 'Method not allowed.');
        if (url.pathname === '/api/geofence-simulator/state') {
          json(response, 200, success(geofenceSimulator.state(), { mode: 'DEMO', persisted: false }));
          return;
        }
        if (url.pathname === '/api/geofence-simulator/reset') {
          const payload = await geofenceSimulator.step('reset');
          json(response, 200, success(payload, { mode: 'DEMO', persisted: false }));
          return;
        }
        const body = await readJsonBody(request);
        if (url.pathname === '/api/geofence-simulator/configure') {
          if (Object.keys(body).some(key => !['vehicle', 'geofences'].includes(key))) throw new ApiError(400, 'INVALID_BODY', 'The request contains unsupported fields.');
          let payload;
          try { payload = geofenceSimulator.configure(body); } catch (error) { throw new ApiError(400, 'INVALID_GEOFENCE', error.message); }
          json(response, 200, success(payload, { mode: 'DEMO', persisted: false }));
          return;
        }
        if (Object.keys(body).some(key => !['action', 'vehicleId'].includes(key)) || typeof body.action !== 'string'
          || (body.vehicleId !== undefined && typeof body.vehicleId !== 'string')) throw new ApiError(400, 'INVALID_BODY', 'The simulation action is invalid.');
        let payload;
        try { payload = await geofenceSimulator.step(body.action, body.vehicleId); } catch (error) { throw new ApiError(400, 'INVALID_SIMULATION_ACTION', error.message); }
        json(response, 200, success(payload, { mode: 'DEMO', persisted: false }));
        return;
      }
      if (url.pathname === '/api/health') {
        json(response, 200, success({ status: 'ok' }));
        return;
      }
      if (url.pathname === '/api/tables' || url.pathname === '/api/vehicle') {
        throw new ApiError(404, 'NOT_FOUND', 'Not found.');
      }
      const identity = await authenticate(request);
      if (isBookingMutation || isBookingAvailability) {
        if (!bookingEngineEnabled) {
          throw new ApiError(503, 'BOOKING_ENGINE_DISABLED', 'Booking operations are not enabled.');
        }
        if (isBookingAvailability) {
          const vehicleId = availabilityMatch[1];
          if (!BOOKING_UUID.test(vehicleId)) throw new ApiError(400, 'INVALID_ID', 'The vehicle ID is invalid.');
          if (!['admin', 'staff', 'customer'].includes(identity.role)) requireStaff(identity);
          const start = url.searchParams.get('start_date');
          const end = url.searchParams.get('end_date');
          if (!validBookingInterval(start, end)) throw new ApiError(400, 'INVALID_DATE_RANGE', 'Start and end must be valid Asia/Manila local timestamps with end after start.');
          const data = await bookingRpc('gfleet_booking_availability', {
            p_vehicle_id: vehicleId, p_start_date: start, p_end_date: end,
          }, identity);
          json(response, 200, success(data));
          return;
        }

        if (url.pathname === '/api/bookings') {
          if (identity.role !== 'customer') requireStaff(identity);
          const body = await readJsonBody(request);
          const allowed = new Set(['vehicle_id', 'start_date', 'end_date']);
          if (Object.keys(body).some((key) => !allowed.has(key))) throw new ApiError(400, 'INVALID_BODY', 'The request contains unsupported fields.');
          if (identity.role !== 'customer') throw new ApiError(403, 'FORBIDDEN', 'Only customers can create their own booking.');
          if (typeof body.vehicle_id !== 'string' || !BOOKING_UUID.test(body.vehicle_id)
            || !validBookingInterval(body.start_date, body.end_date)) {
            throw new ApiError(400, 'INVALID_BODY', 'A valid vehicle ID and Asia/Manila rental interval are required.');
          }
          const idempotencyKey = String(request.headers['idempotency-key'] || '');
          if (!/^[A-Za-z0-9._~-]{8,128}$/.test(idempotencyKey)) {
            throw new ApiError(400, 'INVALID_BODY', 'A valid Idempotency-Key header is required.');
          }
          const result = await bookingRpc('gfleet_booking_create', {
            p_vehicle_id: body.vehicle_id,
            p_start_date: body.start_date,
            p_end_date: body.end_date,
            p_idempotency_key: idempotencyKey,
          }, identity);
          const data = bookingProjection(result?.booking);
          if (!data || !data.booking_id) throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
          const replayed = result.replayed === true;
          json(response, replayed ? 200 : 201, success(data, replayed ? { replayed: true } : {}));
          return;
        }

        const bookingId = actionMatch[1];
        const action = actionMatch[2];
        if (!BOOKING_UUID.test(bookingId)) throw new ApiError(400, 'INVALID_ID', 'The booking ID is invalid.');
        const body = await readJsonBody(request, { allowEmpty: ['approve', 'pickup', 'return'].includes(action) });
        const allowedBodyFields = action === 'reject' ? new Set(['reason'])
          : action === 'cancel' ? new Set(['reason']) : new Set();
        if (Object.keys(body).some((key) => !allowedBodyFields.has(key))) throw new ApiError(400, 'INVALID_BODY', 'The request contains unsupported fields.');
        if (['approve', 'reject', 'pickup', 'return'].includes(action)) requireStaff(identity);
        if (action === 'cancel' && !['customer', 'staff', 'admin'].includes(identity.role)) requireStaff(identity);
        const reason = body.reason === undefined ? null : body.reason;
        if (reason !== null && (typeof reason !== 'string' || reason.length > 1000 || !reason.trim())) {
          throw new ApiError(400, 'INVALID_REASON', 'Reason must be a non-empty string of at most 1000 characters.');
        }
        if (action === 'reject' && reason === null) throw new ApiError(400, 'INVALID_REASON', 'A rejection reason is required.');
        const rpcName = ({ approve: 'gfleet_booking_approve', reject: 'gfleet_booking_reject', cancel: 'gfleet_booking_cancel', pickup: 'gfleet_booking_pickup', return: 'gfleet_booking_return' })[action];
        const rpcBody = { p_booking_id: bookingId };
        if (action === 'reject' || action === 'cancel') rpcBody.p_reason = reason;
        const result = await bookingRpc(rpcName, rpcBody, identity);
        const data = bookingProjection(result?.booking || result);
        if (!data || !data.booking_id) throw new ApiError(502, 'UPSTREAM_FAILURE', 'The requested data is temporarily unavailable.');
        json(response, 200, success(data));
        return;
      }
      if (url.pathname === '/api/session') {
        json(response, 200, success({ role: identity.role }));
        return;
      }
      if (url.pathname === '/api/bookings') {
        const { limit, offset } = validatePage(url);
        const filterStatus = url.searchParams.get('status');
        const validStatuses = new Set(['Pending', 'Approved', 'Active', 'Completed', 'Cancelled']);
        if (filterStatus && !validStatuses.has(filterStatus)) throw new ApiError(400, 'INVALID_QUERY', 'Status is not a valid booking status.');
        const params = new URLSearchParams({ select: BOOKING_FIELDS, order: 'start_date.desc', limit: String(limit), offset: String(offset) });
        if (filterStatus) params.set('booking_status', `eq.${filterStatus}`);
        if (identity.role === 'customer') params.set('customer_id', `eq.${identity.id}`);
        else requireStaff(identity);
        const data = (await rows('BOOKINGS', params, identity)).map((row) => pickFields(row, BOOKING_RESPONSE_FIELDS));
        json(response, 200, success(data, { limit, offset }));
        return;
      }
      if (url.pathname === '/api/vehicles') {
        requireStaff(identity);
        const { limit, offset } = validatePage(url);
        const params = new URLSearchParams({ select: VEHICLE_FIELDS, order: 'vehicle_id.asc', limit: String(limit), offset: String(offset) });
        const data = (await rows('VEHICLE', params, identity)).map((row) => pickFields(row, VEHICLE_RESPONSE_FIELDS));
        json(response, 200, success(data, { limit, offset }));
        return;
      }
      if (url.pathname === '/api/fleet/locations') {
        requireStaff(identity);
        const vehicleParams = new URLSearchParams({ select: 'vehicle_id', order: 'vehicle_id.asc', limit: '1000' });
        const vehicles = await rows('VEHICLE', vehicleParams, identity);
        const latestByVehicle = await Promise.all(vehicles.map(async ({ vehicle_id }) => {
          if (!vehicle_id) return [vehicle_id, null];
          const params = new URLSearchParams({ select: 'vehicle_id,latitude,longitude,speed,timestamp', vehicle_id: 'eq.' + vehicle_id, order: 'timestamp.desc', timestamp: 'not.is.null', limit: '1' });
          const [point] = await rows('TELEMETRY_LOGS', params, identity);
          return [vehicle_id, point ? pickFields(point, TELEMETRY_RESPONSE_FIELDS) : null];
        }));
        const latest = new Map(latestByVehicle);
        const data = vehicles.map(({ vehicle_id }) => ({ vehicle_id, telemetry: latest.get(vehicle_id) || null }));
        json(response, 200, success(data));
        return;
      }
      if (url.pathname === '/api/alerts') {
        requireStaff(identity);
        const { limit, offset } = validatePage(url);
        const params = new URLSearchParams({ select: ALERT_FIELDS, order: 'timestamp.desc', limit: String(limit), offset: String(offset) });
        const data = (await rows('EMERGENCY_ALERTS', params, identity)).map((row) => pickFields(row, ALERT_RESPONSE_FIELDS));
        json(response, 200, success(data, { limit, offset }));
        return;
      }
      if (url.pathname === '/api/staff') {
        requireStaff(identity);
        const params = new URLSearchParams({ select: 'user_id,name,email,phone_number,role', role: 'in.(admin,staff)', order: 'name.asc', limit: '100' });
        json(response, 200, success(await rows('USERS', params, identity)));
        return;
      }
      throw new ApiError(404, 'NOT_FOUND', 'Not found.');
    } catch (error) {
      const result = failure(error);
      json(response, result.status, result.body);
    }
  });
  return server;
}

if (require.main === module) {
  // Load one explicit environment file only when running the server process.
  // Tests that import createApiServer never read either local credential file.
  const runtimeEnv = String(process.env.GFLEET_ENV || '').toLowerCase();
  let envFile;
  try {
    envFile = getEnvironmentFile(runtimeEnv);
  } catch {
    console.error('GFLEET_ENV must be either staging or production.');
    process.exit(1);
  }
  let serverEnv = process.env;
  if (runtimeEnv === 'staging') {
    let stagingFileEnv;
    try {
      stagingFileEnv = require('dotenv').parse(fs.readFileSync(path.join(__dirname, envFile)));
    } catch {
      console.error('The staging environment file is missing or unreadable.');
      process.exit(1);
    }
    if (String(stagingFileEnv.GFLEET_ENV || '').toLowerCase() !== 'staging') {
      console.error('The staging environment file must declare GFLEET_ENV=staging.');
      process.exit(1);
    }
    serverEnv = isolateStagingEnvironment(stagingFileEnv);
  } else {
    require('dotenv').config({ path: path.join(__dirname, envFile) });
  }
  const server = createApiServer({ env: serverEnv });
  const port = Number(serverEnv.PORT || 4000);
  const host = serverEnv.HOST || '127.0.0.1';
  server.on('error', (error) => {
    if (error.code === 'EADDRINUSE') {
      console.error(`Port ${port} is already in use.`);
      process.exitCode = 1;
      return;
    }
    throw error;
  });
  server.listen(port, host, () => console.log(`G-FLEET API listening on http://${host}:${port}`));
}

module.exports = {
  createApiServer, validatePage, pickFields, resolveSupabaseConfig,
  getEnvironmentFile, isolateStagingEnvironment,
};

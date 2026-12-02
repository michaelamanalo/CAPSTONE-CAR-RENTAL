/*
  Real Supabase rows may use different casing/naming than what the UI
  expects (e.g. plate_number vs plate). `pick` tries a list of candidate
  column names — exact match first, then case-insensitive — so pages
  don't break the moment a column name doesn't match a guess exactly.
  Tighten these candidate lists once you know your real schema.
*/
export function pick(row, candidates, fallback) {
  if (!row) return fallback;
  for (const key of candidates) {
    if (row[key] !== undefined && row[key] !== null && row[key] !== '') return row[key];
  }
  const lower = Object.fromEntries(Object.entries(row).map(([k, v]) => [k.toLowerCase(), v]));
  for (const key of candidates) {
    const v = lower[key.toLowerCase()];
    if (v !== undefined && v !== null && v !== '') return v;
  }
  return fallback;
}

export function numOrNull(value) {
  if (value === null || value === undefined || (typeof value === 'string' && value.trim() === '')) return null;
  const n = Number(value);
  return Number.isFinite(n) ? n : null;
}

export function normalizeVehicle(row) {
  const brand = pick(row, ['brand'], '');
  const modelName = pick(row, ['model_name', 'model'], 'Unnamed vehicle');
  return {
    id: pick(row, ['vehicle_id', 'id'], '—'),
    model: [brand, modelName].filter(Boolean).join(' ') || modelName,
    plate: pick(row, ['plate_number', 'plate'], '—'),
    vehicleType: pick(row, ['vehicle_type'], '—'),
    rate: numOrNull(pick(row, ['rental_rate_per_day'], null)),
    status: pick(row, ['status'], 'Available'),
    trackerDeviceId: pick(row, ['tracker_device_id'], null),
    // Live position isn't stored on VEHICLE — it comes from the latest
    // matching TELEMETRY_LOGS row. Dashboard.jsx fills these in after
    // fetching both tables; they default to "no data yet" here.
    speed: 0,
    lat: null,
    lng: null,
    lastUpdate: '—',
  };
}

// VEHICLE.status uses your own vocabulary (Available/Rented/Maintainance),
// not a generic active/idle/offline set. This maps real values to a
// {tone, label} pair so the UI's color-coding still makes sense. Add more
// cases here if new status values show up.
export function vehicleStatusMeta(rawStatus) {
  const key = (rawStatus || '').trim().toLowerCase();
  if (key === 'available') return { tone: 'active', label: 'Available' };
  if (key === 'rented') return { tone: 'idle', label: 'Rented' };
  if (key.startsWith('maint')) return { tone: 'offline', label: 'Maintenance' };
  return { tone: 'offline', label: rawStatus || 'Unknown' };
}

export function normalizeTelemetry(row) {
  return {
    vehicleId: pick(row, ['vehicle_id'], null),
    lat: numOrNull(pick(row, ['latitude'], null)),
    lng: numOrNull(pick(row, ['longitude'], null)),
    speed: numOrNull(pick(row, ['speed'], 0)) ?? 0,
    recordedAt: pick(row, ['timestamp'], null),
  };
}
export function normalizeBooking(row) {
  const customerId = pick(row, ['customer_id'], null);
  const customerName = pick(row, ['customer_name', 'renter_name', 'full_name'], null);
  return {
    id: pick(row, ['booking_id'], '—'),
    customerId,
    customer: customerName || 'Customer details unavailable',
    phone: pick(row, ['customer_phone', 'phone_number', 'phone'], ''),
    email: pick(row, ['customer_email', 'email'], ''),
    vehicleId: pick(row, ['vehicle_id'], '—'),
    vehicle: '',
    start: pick(row, ['start_date'], '—'),
    end: pick(row, ['end_date'], '—'),
    totalAmount: numOrNull(pick(row, ['total_amount'], null)),
    createdAt: pick(row, ['created_at'], null),
    actualPickupAt: pick(row, ['actual_pickup_at'], null),
    actualReturnAt: pick(row, ['actual_return_at'], null),
    rejectionReason: pick(row, ['rejection_reason'], null),
    cancellationReason: pick(row, ['cancellation_reason'], null),
    statusHistory: Array.isArray(row?.status_history) ? row.status_history : [],
    vehicleName: pick(row, ['vehicle_name'], null),
    vehiclePlate: pick(row, ['vehicle_plate', 'plate_number'], null),
    status: String(pick(row, ['booking_status'], 'Pending')).toLowerCase(),
  };
}
export function normalizeAlert(row) {
  const latitude = numOrNull(pick(row, ['latitude'], null));
  const longitude = numOrNull(pick(row, ['longitude'], null));
  const geofence = String(pick(row, ['alert_type'], '')).toLowerCase() === 'geofence';
  const status = String(pick(row, ['status'], '')).toLowerCase();
  return {
    id: pick(row, ['alert_id'], '—'),
    bookingId: pick(row, ['booking_id'], null),
    vehicleId: pick(row, ['vehicle_id'], '—'),
    type: geofence ? 'geofence' : String(pick(row, ['alert_type'], 'geofence')).toLowerCase(),
    message: pick(row, ['description', 'title'], 'No description provided.'),
    time: pick(row, ['occurred_at', 'timestamp'], '—'),
    location: latitude !== null && longitude !== null ? `${latitude}, ${longitude}` : '—',
    acknowledged: status === 'acknowledged' || status === 'resolved'
      || Boolean(pick(row, ['acknowledged_at'], null)),
    incidentStatus: status || null,
    severity: pick(row, ['severity'], null),
    geofenceId: pick(row, ['geofence_id'], null),
    geofenceName: pick(row, ['geofence_name'], null),
    violationType: pick(row, ['violation_type'], null),
    source: pick(row, ['source'], null),
    provisional: Boolean(pick(row, ['is_provisional'], false)),
    sourceEventId: pick(row, ['source_event_id'], null),
    acknowledgedBy: pick(row, ['acknowledged_by'], null),
    acknowledgedAt: pick(row, ['acknowledged_at'], null),
    resolvedAt: pick(row, ['resolved_at'], null),
  };
}

export function normalizeUser(row) {
  return {
    id: pick(row, ['user_id', 'id'], '—'),
    name: pick(row, ['name'], 'Unnamed user'),
    email: pick(row, ['email'], '—'),
    phone: pick(row, ['phone_number', 'phone'], '—'),
    role: pick(row, ['role'], 'customer'),
  };
}

export function normalizeLog(row) {
  return {
    id: pick(row, ['id', 'log_id'], Math.random().toString(36)),
    time: pick(row, ['time', 'created_at', 'timestamp'], '—'),
    text: pick(row, ['text', 'description', 'message'], 'No description.'),
  };
}

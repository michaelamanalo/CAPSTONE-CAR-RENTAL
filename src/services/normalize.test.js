import { normalizeAlert } from './normalize';

test('normalizes durable geofence incident metadata for Alerts details', () => {
  expect(normalizeAlert({
    alert_id: 'incident-1', vehicle_id: 'vehicle-1', geofence_id: 'fence-1', geofence_name: 'Restricted depot',
    alert_type: 'geofence', violation_type: 'restricted_area_entry', severity: 'critical',
    latitude: 8.15, longitude: 125.12, occurred_at: '2026-12-02T00:00:00Z',
    source: 'tracker', is_provisional: false, status: 'acknowledged', acknowledged_by: 'staff-1',
    acknowledged_at: '2026-12-02T00:02:00Z', resolved_at: null,
  })).toMatchObject({
    id: 'incident-1', type: 'geofence', vehicleId: 'vehicle-1', geofenceId: 'fence-1',
    geofenceName: 'Restricted depot', violationType: 'restricted_area_entry', severity: 'critical',
    location: '8.15, 125.12', source: 'tracker', provisional: false,
    incidentStatus: 'acknowledged', acknowledged: true, acknowledgedBy: 'staff-1',
    acknowledgedAt: '2026-12-02T00:02:00Z', resolvedAt: null,
  });
});

test('keeps provisional and open geofence incidents distinct from acknowledgements', () => {
  expect(normalizeAlert({ alert_id: 'incident-2', alert_type: 'geofence', status: 'open', is_provisional: true }))
    .toMatchObject({ acknowledged: false, incidentStatus: 'open', provisional: true });
});

export const SOS_DEMO_STORAGE_KEY = 'gfleet.sos-demo.v1';

export function isSosPreviewEnabled({ nodeEnv, flag }) {
  return nodeEnv === 'development' && flag === 'true';
}

export function createDemoSos(timestamp = new Date().toISOString()) {
  return {
    id: 'SOS-DEMO-001', customerName: 'Mika Demo', customerId: 'CUSTOMER-DEMO-001',
    bookingId: 'BK-DEMO-204', vehicleId: 'VEHICLE-DEMO-04', vehicleLabel: 'Nissan Almera Demo',
    reportedAt: timestamp, latitude: 8.1574, longitude: 125.1278,
    description: 'Fictional SOS preview for dashboard review.', acknowledged: false,
    acknowledgedAt: null, resolved: false, demo: true,
  };
}

function validAlert(value) {
  return value && value.demo === true && value.id === 'SOS-DEMO-001'
    && typeof value.reportedAt === 'string' && typeof value.acknowledged === 'boolean'
    && typeof value.resolved === 'boolean';
}

export function readDemoSos(storage) {
  try {
    const value = JSON.parse(storage?.getItem(SOS_DEMO_STORAGE_KEY) || 'null');
    return validAlert(value) ? value : null;
  } catch { return null; }
}

export function writeDemoSos(storage, alert) {
  try {
    if (!storage || !validAlert(alert)) return false;
    storage.setItem(SOS_DEMO_STORAGE_KEY, JSON.stringify(alert));
    return true;
  } catch { return false; }
}

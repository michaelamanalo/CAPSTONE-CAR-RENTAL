const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function normalizeTelemetryObservation(input, { vehicleId, source, sourceDeviceId, now = () => new Date(), simulation = false } = {}) {
  if (!UUID.test(String(vehicleId || ''))) throw new Error('A backend-verified vehicle UUID is required.');
  if (!['tracker', 'mobile_fallback', 'simulation'].includes(source)) throw new Error('A trusted telemetry source is required.');
  if (typeof sourceDeviceId !== 'string' || !sourceDeviceId.trim() || sourceDeviceId.length > 160) throw new Error('A trusted source device identifier is required.');
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw new Error('A telemetry observation is required.');
  const latitude = Number(input.latitude);
  const longitude = Number(input.longitude);
  if (!Number.isFinite(latitude) || Math.abs(latitude) > 90 || !Number.isFinite(longitude) || Math.abs(longitude) > 180) {
    throw new Error('Telemetry coordinates are invalid.');
  }
  const observedAt = new Date(input.observedAt);
  if (!Number.isFinite(observedAt.getTime())) throw new Error('Telemetry observation time is invalid.');
  const optionalNumber = (key, min, max) => {
    if (input[key] === undefined || input[key] === null) return null;
    const value = Number(input[key]);
    if (!Number.isFinite(value) || value < min || value > max) throw new Error(`Telemetry ${key} is invalid.`);
    return value;
  };
  const sourceEventId = input.sourceEventId;
  if (typeof sourceEventId !== 'string' || !sourceEventId.trim() || sourceEventId.length > 200) throw new Error('A source event identifier is required.');
  const received = now();
  const receivedAt = received instanceof Date ? received.toISOString() : new Date(received).toISOString();
  return Object.freeze({
    provider: source,
    sourceDeviceId: sourceDeviceId.trim(),
    vehicleId: String(vehicleId),
    sourceEventId: sourceEventId.trim(),
    latitude,
    longitude,
    speedKmh: optionalNumber('speedKmh', 0, 300),
    heading: optionalNumber('heading', 0, 360),
    accuracyMeters: optionalNumber('accuracyMeters', 0, 10000),
    observedAt: observedAt.toISOString(),
    receivedAt,
    simulation: Boolean(simulation),
  });
}

class TrackingSourceSelector {
  constructor({ trackerStaleAfterMs = 120000, mobileStaleAfterMs = 30000, trackerResumeConfirmations = 2 } = {}) {
    this.trackerStaleAfterMs = trackerStaleAfterMs;
    this.mobileStaleAfterMs = mobileStaleAfterMs;
    this.trackerResumeConfirmations = Math.max(1, Math.floor(trackerResumeConfirmations));
    this.lastSource = null;
    this.lastResult = null;
    this.trackerResumeCount = 0;
    this.lastTrackerEventId = null;
  }

  select({ tracker = null, mobile = null, now = Date.now() } = {}) {
    const instant = now instanceof Date ? now.getTime() : Number(now);
    const fresh = (observation, maxAge) => observation && observation.simulation !== true
      && Number.isFinite(new Date(observation.observedAt).getTime())
      && instant - new Date(observation.observedAt).getTime() >= 0
      && instant - new Date(observation.observedAt).getTime() <= maxAge;
    const trackerFresh = fresh(tracker, this.trackerStaleAfterMs);
    const mobileFresh = fresh(mobile?.observation, this.mobileStaleAfterMs)
      && mobile.assignmentVerified === true && mobile.bookingActive === true && mobile.sharingAuthorized === true;

    if (trackerFresh) {
      if (tracker.sourceEventId !== this.lastTrackerEventId) {
        this.lastTrackerEventId = tracker.sourceEventId;
        this.trackerResumeCount += 1;
      }
      if (this.lastSource === 'mobile_fallback' && this.trackerResumeCount < this.trackerResumeConfirmations && mobileFresh) {
        return { status: 'fresh', source: 'mobile_fallback', observation: mobile.observation, provisional: true };
      }
      this.lastSource = 'tracker';
      this.trackerResumeCount = 0;
      this.lastResult = { status: 'fresh', source: 'tracker', observation: tracker, provisional: false };
      return this.lastResult;
    }

    this.trackerResumeCount = 0;
    this.lastTrackerEventId = null;
    if (mobileFresh) {
      this.lastSource = 'mobile_fallback';
      this.lastResult = { status: 'fresh', source: 'mobile_fallback', observation: mobile.observation, provisional: true };
      return this.lastResult;
    }
    this.lastSource = null;
    const authorizedMobileCandidate = mobile?.assignmentVerified === true && mobile.bookingActive === true && mobile.sharingAuthorized === true;
    const hadLocation = Boolean(tracker || (authorizedMobileCandidate && mobile?.observation) || this.lastResult);
    this.lastResult = { status: hadLocation ? 'stale' : 'unavailable', source: null, observation: null, provisional: false };
    return this.lastResult;
  }
}

module.exports = { normalizeTelemetryObservation, TrackingSourceSelector };

const CACHE_TTL_MS = 24 * 60 * 60 * 1000;
const MIN_REQUEST_INTERVAL_MS = 1_000;
const MAX_RESULTS = 8;
const MAX_CACHE_ENTRIES = 500;
const REGISTERED_CANDIDATE_TTL_MS = 15 * 60 * 1000;
const { booleanValid } = require('@turf/boolean-valid');

function isPosition(value) {
  return Array.isArray(value) && value.length >= 2
    && Number.isFinite(value[0]) && Number.isFinite(value[1])
    && Math.abs(value[0]) <= 180 && Math.abs(value[1]) <= 90;
}

function validRing(ring) {
  if (!Array.isArray(ring) || ring.length < 4 || ring.length > 4_096
    || !ring.every(point => Array.isArray(point) && point.length === 2 && isPosition(point))
    || ring[0][0] !== ring[ring.length - 1][0] || ring[0][1] !== ring[ring.length - 1][1]) return false;
  const open = ring.slice(0, -1);
  if (new Set(open.map(point => `${point[0]},${point[1]}`)).size < 3) return false;
  if (open.some((point, index) => point[0] === open[(index + 1) % open.length][0]
    && point[1] === open[(index + 1) % open.length][1])) return false;
  let area = 0;
  for (let index = 0; index < open.length; index += 1) {
    const [x1, y1] = open[index]; const [x2, y2] = open[(index + 1) % open.length];
    area += x1 * y2 - x2 * y1;
  }
  if (Math.abs(area) <= Number.EPSILON) return false;
  for (let i = 0; i < open.length; i += 1) {
    for (let j = i + 1; j < open.length; j += 1) {
      if (j === i + 1 || (i === 0 && j === open.length - 1)) continue;
      if (segmentsIntersect(open[i], open[(i + 1) % open.length], open[j], open[(j + 1) % open.length])) return false;
    }
  }
  return true;
}

function orientation(a, b, c) {
  const value = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
  const scale = Math.max(1, Math.abs(a[0]), Math.abs(a[1]), Math.abs(b[0]), Math.abs(b[1]), Math.abs(c[0]), Math.abs(c[1]));
  return Math.abs(value) <= Number.EPSILON * scale * scale * 16 ? 0 : Math.sign(value);
}

function onSegment(a, b, point) {
  return orientation(a, b, point) === 0 && point[0] >= Math.min(a[0], b[0]) && point[0] <= Math.max(a[0], b[0])
    && point[1] >= Math.min(a[1], b[1]) && point[1] <= Math.max(a[1], b[1]);
}

function segmentsIntersect(a, b, c, d) {
  const o1 = orientation(a, b, c); const o2 = orientation(a, b, d);
  const o3 = orientation(c, d, a); const o4 = orientation(c, d, b);
  return (o1 !== o2 && o3 !== o4)
    || (o1 === 0 && onSegment(a, b, c)) || (o2 === 0 && onSegment(a, b, d))
    || (o3 === 0 && onSegment(c, d, a)) || (o4 === 0 && onSegment(c, d, b));
}

function pointInRing(point, ring) {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i, i += 1) {
    if (onSegment(ring[j], ring[i], point)) return 0;
    const crosses = (ring[i][1] > point[1]) !== (ring[j][1] > point[1])
      && point[0] < ((ring[j][0] - ring[i][0]) * (point[1] - ring[i][1])) / (ring[j][1] - ring[i][1]) + ring[i][0];
    if (crosses) inside = !inside;
  }
  return inside ? 1 : -1;
}

function ringsIntersect(first, second) {
  const firstOpen = first.slice(0, -1); const secondOpen = second.slice(0, -1);
  return firstOpen.some((point, index) => secondOpen.some((other, otherIndex) =>
    segmentsIntersect(point, firstOpen[(index + 1) % firstOpen.length], other, secondOpen[(otherIndex + 1) % secondOpen.length])));
}

function validPolygonCoordinates(coordinates) {
  if (!Array.isArray(coordinates) || coordinates.length === 0) return false;
  let positions = 0;
  const polygons = [];
  for (const rings of coordinates) {
    if (!Array.isArray(rings) || rings.length === 0) return false;
    const validRings = [];
    for (const ring of rings) {
      if (!validRing(ring)) return false;
      positions += ring.length;
      if (positions > 20_000) return false;
      validRings.push(ring);
    }
    const shell = validRings[0];
    for (const hole of validRings.slice(1)) {
      if (ringsIntersect(shell, hole) || pointInRing(hole[0], shell) !== 1) return false;
    }
    const holes = validRings.slice(1);
    for (let first = 0; first < holes.length; first += 1) {
      for (let second = first + 1; second < holes.length; second += 1) {
        if (ringsIntersect(holes[first], holes[second])
          || pointInRing(holes[first][0], holes[second]) !== -1
          || pointInRing(holes[second][0], holes[first]) !== -1) return false;
      }
    }
    polygons.push(validRings);
  }
  for (let first = 0; first < polygons.length; first += 1) {
    for (let second = first + 1; second < polygons.length; second += 1) {
      const firstShell = polygons[first][0]; const secondShell = polygons[second][0];
      if (ringsIntersect(firstShell, secondShell)
        || pointInRing(firstShell[0], secondShell) === 1
        || pointInRing(secondShell[0], firstShell) === 1) return false;
    }
  }
  return true;
}

function validBoundaryGeometry(geometry) {
  if (!geometry || typeof geometry !== 'object') return false;
  if (!['Polygon', 'MultiPolygon'].includes(geometry.type)) return false;
  try {
    if (!booleanValid(geometry)) return false;
  } catch { return false; }
  if (geometry.type === 'Polygon') return validPolygonCoordinates([geometry.coordinates]);
  return validPolygonCoordinates(geometry.coordinates);
}

function classifyAdministrativeFeature(feature) {
  const properties = feature?.properties || {};
  const category = properties.category || properties.class;
  if (category !== 'boundary' || properties.type !== 'administrative') return null;
  const osmType = String(properties.osm_type || '').toLowerCase();
  const osmId = String(properties.osm_id || '');
  if (!['node', 'way', 'relation'].includes(osmType) || !/^\d+$/.test(osmId)) return null;
  if (!validBoundaryGeometry(feature.geometry)) return null;
  const address = properties.address || {};
  const name = String(properties.name || properties.namedetails?.name || properties.display_name?.split(',')[0] || '').trim();
  const country = String(address.country || '').trim();
  if (!name || !country) return null;
  return {
    name,
    displayName: String(properties.display_name || `${name}, ${country}`),
    administrativeLevel: String(properties.extratags?.admin_level || properties.admin_level || '').trim() || null,
    country,
    address,
    sourceProvider: 'nominatim',
    sourceId: `${osmType}/${osmId}`,
    geometry: feature.geometry,
  };
}

function createAdministrativeBoundaryAdapter({
  fetchImpl = fetch,
  now = () => Date.now(),
  endpoint = 'https://nominatim.openstreetmap.org/search',
  userAgent = 'G-FLEET/1.0 administrative boundary selector',
  cacheTtlMs = CACHE_TTL_MS,
  minRequestIntervalMs = MIN_REQUEST_INTERVAL_MS,
} = {}) {
  const cache = new Map();
  const registeredCandidates = new Map();
  let lastRequestAt = -Infinity;

  async function search(query) {
    if (typeof query !== 'string' || query.trim().length < 2 || query.trim().length > 120) {
      const error = new Error('Search text must be between 2 and 120 characters.');
      error.code = 'INVALID_QUERY';
      throw error;
    }
    const normalized = query.trim().replace(/\s+/g, ' ').toLocaleLowerCase();
    const cached = cache.get(normalized);
    if (cached && now() - cached.savedAt < cacheTtlMs) return structuredClone(cached.value);
    const waitMs = minRequestIntervalMs - (now() - lastRequestAt);
    if (waitMs > 0) {
      const error = new Error('Boundary search is rate limited. Wait before searching again.');
      error.code = 'RATE_LIMITED';
      throw error;
    }

    const url = new URL(endpoint);
    url.searchParams.set('q', query.trim());
    url.searchParams.set('format', 'geojson');
    url.searchParams.set('polygon_geojson', '1');
    url.searchParams.set('addressdetails', '1');
    url.searchParams.set('extratags', '1');
    url.searchParams.set('limit', String(MAX_RESULTS));
    lastRequestAt = now();
    let response;
    try {
      response = await fetchImpl(url, {
        headers: { Accept: 'application/geo+json, application/json', 'User-Agent': userAgent },
        signal: AbortSignal.timeout(10_000),
      });
    } catch {
      const error = new Error('Administrative boundary search is temporarily unavailable.');
      error.code = 'PROVIDER_UNAVAILABLE';
      throw error;
    }
    if (!response.ok) {
      const error = new Error('Administrative boundary search is temporarily unavailable.');
      error.code = 'PROVIDER_UNAVAILABLE';
      throw error;
    }
    let payload;
    try { payload = await response.json(); } catch {
      const error = new Error('Administrative boundary search returned invalid data.');
      error.code = 'INVALID_PROVIDER_RESPONSE';
      throw error;
    }
    const features = Array.isArray(payload?.features) ? payload.features : [];
    const results = features.map(classifyAdministrativeFeature).filter(Boolean).slice(0, MAX_RESULTS);
    const value = { results, unavailable: results.length === 0 };
    cache.set(normalized, { savedAt: now(), value });
    while (cache.size > MAX_CACHE_ENTRIES) cache.delete(cache.keys().next().value);
    return structuredClone(value);
  }

  function verifyCandidate(candidate) {
    if (!candidate || typeof candidate.sourceId !== 'string') return null;
    for (const entry of cache.values()) {
      if (now() - entry.savedAt >= cacheTtlMs) continue;
      const match = entry.value.results.find(result => result.sourceId === candidate.sourceId
        && JSON.stringify(result.geometry) === JSON.stringify(candidate.geometry));
      if (match) return structuredClone(match);
    }
    return null;
  }

  function rememberRegisteredCandidate(candidateId, candidate) {
    if (typeof candidateId !== 'string' || !candidateId || !candidate || !verifyCandidate(candidate)) return false;
    registeredCandidates.set(candidateId, { savedAt: now(), candidate: structuredClone(candidate) });
    while (registeredCandidates.size > MAX_CACHE_ENTRIES) registeredCandidates.delete(registeredCandidates.keys().next().value);
    return true;
  }

  function verifyRegisteredCandidate(candidateId) {
    const entry = registeredCandidates.get(candidateId);
    if (!entry || now() - entry.savedAt >= REGISTERED_CANDIDATE_TTL_MS) return null;
    return structuredClone(entry.candidate);
  }

  return { search, verifyCandidate, rememberRegisteredCandidate, verifyRegisteredCandidate };
}

module.exports = { createAdministrativeBoundaryAdapter, validBoundaryGeometry };

const test = require('node:test');
const assert = require('node:assert/strict');
const { createAdministrativeBoundaryAdapter, validBoundaryGeometry } = require('./administrativeBoundary.cjs');

const polygon = {
  type: 'Polygon',
  coordinates: [[[124, 7], [125, 7], [125, 8], [124, 8], [124, 7]], [[124.2, 7.2], [124.3, 7.2], [124.3, 7.3], [124.2, 7.2]]],
};
const multipolygon = { type: 'MultiPolygon', coordinates: [polygon.coordinates, [[[126, 7], [127, 7], [127, 8], [126, 7]]]] };
const feature = (name, geometry = polygon, extra = {}) => ({
  type: 'Feature', geometry,
  properties: {
    osm_type: 'relation', osm_id: 48393, category: 'boundary', type: 'administrative',
    display_name: `${name}, Northern Mindanao, Philippines`, address: { province: name, state: 'Northern Mindanao', country: 'Philippines' },
    extratags: { admin_level: '4' }, ...extra,
  },
});

test('search returns only real administrative Polygon or MultiPolygon boundaries with OSM identity', async () => {
  const adapter = createAdministrativeBoundaryAdapter({
    fetchImpl: async () => ({ ok: true, json: async () => ({ type: 'FeatureCollection', features: [feature('Bukidnon'), feature('Bukidnon Island', multipolygon)] }) }),
    now: () => 10_000,
  });

  const result = await adapter.search('Bukidnon, Philippines');

  assert.equal(result.results.length, 2);
  assert.equal(result.results[0].name, 'Bukidnon');
  assert.equal(result.results[0].administrativeLevel, '4');
  assert.equal(result.results[0].country, 'Philippines');
  assert.equal(result.results[0].sourceId, 'relation/48393');
  assert.deepEqual(result.results[0].geometry, polygon);
  assert.equal(result.results[0].geometry.coordinates.length, 2);
  assert.equal(result.results[1].geometry.type, 'MultiPolygon');
});

test('search marks point, bbox-only, and non-administrative candidates unavailable', async () => {
  const point = feature('Bukidnon', { type: 'Point', coordinates: [124, 8] });
  const bboxOnly = { ...feature('Bukidnon City'), geometry: null, bbox: [124, 7, 125, 8] };
  const poi = feature('Bukidnon Resort', polygon, { category: 'tourism', type: 'attraction' });
  const adapter = createAdministrativeBoundaryAdapter({ fetchImpl: async () => ({ ok: true, json: async () => ({ features: [point, bboxOnly, poi] }) }), now: () => 10_000 });

  const result = await adapter.search('Bukidnon');

  assert.deepEqual(result.results, []);
  assert.equal(result.unavailable, true);
});

test('search rejects malformed polygon coordinates instead of returning a fabricated shape', async () => {
  const invalid = feature('Bukidnon', { type: 'Polygon', coordinates: [[[124, 7], [999, 8], [125, 7], [124, 7]]] });
  const adapter = createAdministrativeBoundaryAdapter({ fetchImpl: async () => ({ ok: true, json: async () => ({ features: [invalid] }) }), now: () => 10_000 });

  assert.equal((await adapter.search('Bukidnon')).unavailable, true);
});

test('geometry validation rejects self intersections, zero area, invalid holes, and overlapping multipolygons', () => {
  assert.equal(validBoundaryGeometry({ type: 'Polygon', coordinates: [[[0, 0], [2, 2], [0, 2], [2, 0], [0, 0]]] }), false);
  assert.equal(validBoundaryGeometry({ type: 'Polygon', coordinates: [[[0, 0], [1, 0], [2, 0], [0, 0]]] }), false);
  assert.equal(validBoundaryGeometry({ type: 'Polygon', coordinates: [[[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]], [[5, 5], [6, 5], [6, 6], [5, 6], [5, 5]]] }), false);
  const overlap = { type: 'MultiPolygon', coordinates: [
    [[[0, 0], [2, 0], [2, 2], [0, 2], [0, 0]]],
    [[[1, 1], [3, 1], [3, 3], [1, 3], [1, 1]]],
  ] };
  assert.equal(validBoundaryGeometry(overlap), false);
  assert.equal(validBoundaryGeometry({ type: 'Polygon', coordinates: [[[0, 0], [2, 0], [2, 2], [0, 2]]] }), false);
  assert.equal(validBoundaryGeometry({ type: 'Polygon', coordinates: [[[0, 0, 3], [2, 0, 3], [2, 2, 3], [0, 0, 3]]] }), false);
});

test('geometry validation accepts a valid polygon with a contained hole and disjoint multipolygon', () => {
  assert.equal(validBoundaryGeometry(polygon), true);
  assert.equal(validBoundaryGeometry(multipolygon), true);
});

test('search cache avoids repeating provider requests for the same normalized query', async () => {
  let requests = 0;
  const adapter = createAdministrativeBoundaryAdapter({
    fetchImpl: async () => { requests += 1; return { ok: true, json: async () => ({ features: [feature('Bukidnon')] }) }; },
    now: () => 10_000,
  });

  await adapter.search(' Bukidnon, Philippines ');
  await adapter.search('bukidnon, philippines');

  assert.equal(requests, 1);
});

test('assignment candidate verification rejects geometry changed by the browser', async () => {
  const adapter = createAdministrativeBoundaryAdapter({
    fetchImpl: async () => ({ ok: true, json: async () => ({ features: [feature('Bukidnon')] }) }),
    now: () => 10_000,
  });
  const [canonical] = (await adapter.search('Bukidnon')).results;

  assert.deepEqual(adapter.verifyCandidate(canonical), canonical);
  assert.equal(adapter.verifyCandidate({ ...canonical, geometry: { type: 'Polygon', coordinates: [] } }), null);
  assert.equal(adapter.verifyCandidate({ ...canonical, name: 'Fabricated name' }).name, 'Bukidnon');
});

test('assignment candidate verification expires with its search cache entry', async () => {
  let now = 10_000;
  const adapter = createAdministrativeBoundaryAdapter({
    fetchImpl: async () => ({ ok: true, json: async () => ({ features: [feature('Bukidnon')] }) }),
    now: () => now,
    cacheTtlMs: 100,
    minRequestIntervalMs: 0,
  });
  const [candidate] = (await adapter.search('Bukidnon')).results;
  now += 101;

  assert.equal(adapter.verifyCandidate(candidate), null);
});

test('only a registered opaque candidate ID resolves to the immutable verified boundary', async () => {
  const adapter = createAdministrativeBoundaryAdapter({ fetchImpl: async () => ({ ok: true, json: async () => ({ features: [feature('Bukidnon')] }) }), now: () => 10_000 });
  const [candidate] = (await adapter.search('Bukidnon')).results;

  adapter.rememberRegisteredCandidate('trusted-candidate-id', candidate);

  assert.equal(adapter.verifyRegisteredCandidate('trusted-candidate-id').sourceId, candidate.sourceId);
  assert.equal(adapter.verifyRegisteredCandidate('invented-id'), null);
});

test('registered candidate IDs expire no later than the database candidate TTL', async () => {
  let now = 10_000;
  const adapter = createAdministrativeBoundaryAdapter({ fetchImpl: async () => ({ ok: true, json: async () => ({ features: [feature('Bukidnon')] }) }), now: () => now });
  const [candidate] = (await adapter.search('Bukidnon')).results;
  adapter.rememberRegisteredCandidate('candidate-id', candidate);
  now += 15 * 60 * 1000;
  assert.equal(adapter.verifyRegisteredCandidate('candidate-id'), null);
});

test('search enforces the public provider request interval across distinct queries', async () => {
  let now = 10_000;
  let requests = 0;
  const adapter = createAdministrativeBoundaryAdapter({
    fetchImpl: async () => { requests += 1; return { ok: true, json: async () => ({ features: [] }) }; },
    now: () => now,
  });

  await adapter.search('Bukidnon');
  await assert.rejects(adapter.search('Malaybalay'), error => error.code === 'RATE_LIMITED');
  now += 1_000;
  await adapter.search('Malaybalay');

  assert.equal(requests, 2);
});

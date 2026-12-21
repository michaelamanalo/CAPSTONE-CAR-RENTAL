'use strict';

const { createAdministrativeBoundaryAdapter } = require('../server/geofence/administrativeBoundary.cjs');

async function main() {
  const [queryA, queryB] = process.argv.slice(2);
  const endpoint = String(process.env.GFLEET_BOUNDARY_SEARCH_URL || 'https://nominatim.openstreetmap.org/search').trim();
  const userAgent = String(process.env.GFLEET_BOUNDARY_USER_AGENT || '').trim();
  let parsedEndpoint;
  try { parsedEndpoint = new URL(endpoint); } catch { throw new Error('boundary endpoint configuration is invalid'); }
  if (parsedEndpoint.protocol !== 'https:' || parsedEndpoint.hostname !== 'nominatim.openstreetmap.org'
      || parsedEndpoint.pathname.replace(/\/+$/, '') !== '/search'
      || parsedEndpoint.username || parsedEndpoint.password || parsedEndpoint.search || parsedEndpoint.hash
      || userAgent.length < 10 || /[\r\n]/.test(userAgent)) {
    throw new Error('boundary provider must be HTTPS Nominatim with an identifying User-Agent');
  }
  if (![queryA, queryB].every(query => typeof query === 'string' && query.trim().length >= 2 && query.trim().length <= 120)) {
    throw new Error('two valid administrative-area search queries are required');
  }

  const adapter = createAdministrativeBoundaryAdapter({ endpoint, userAgent });
  const selected = [];
  for (const [index, query] of [queryA, queryB].entries()) {
    if (index > 0) await new Promise(resolve => setTimeout(resolve, 1_100));
    const result = await adapter.search(query);
    const candidate = result.results[0];
    if (!candidate) throw new Error('provider returned no validated administrative Polygon or MultiPolygon');
    selected.push({
      administrative_level: candidate.administrativeLevel,
      area_name: candidate.name,
      boundary_snapshot: candidate.geometry,
      country: candidate.country,
      display_name: candidate.displayName,
      source_id: candidate.sourceId,
      source_provider: candidate.sourceProvider,
    });
  }
  process.stdout.write(`${JSON.stringify(selected)}\n`);
}

main().catch(() => {
  process.stderr.write('Boundary fixture search/validation failed; no provider payload or secret was printed.\n');
  process.exitCode = 1;
});

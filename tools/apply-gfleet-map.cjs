'use strict';
// From repository root: node tools/apply-gfleet-map.cjs
// Offline patch; does not modify backend, database, Supabase or GitHub.
const fs = require('node:fs');
const path = require('node:path');
const root = process.cwd();
const dash = path.join(root, 'src/pages/Dashboard.jsx');
const css = path.join(root, 'src/pages/Dashboard.css');
const map = path.join(root, 'src/components/maps/FleetGoogleMap.jsx');
const mapCss = path.join(root, 'src/components/maps/FleetGoogleMap.css');
if (![dash, css, map, mapCss].every(fs.existsSync)) {
  console.error('Required files missing. Copy patch files to repository root, then run this script from there.');
  process.exit(1);
}
const old = fs.readFileSync(dash, 'utf8');
if (old.includes('<FleetGoogleMap')) { console.log('Already applied.'); process.exit(0); }
const signatures = ["import './Dashboard.css';", 'function markerPosition(', 'function formatGpsUpdate(',
  '  const [zoom, setZoom] = useState(1);', '  function updateZoom(nextZoom) {',
  '          <div className="dashboard-map-toolbar">', '          <div className="dashboard-map-legend"'];
const missing = signatures.filter(x => !old.includes(x));
if (missing.length) { console.error('Source differs from audited main; no changes made.', missing); process.exit(1); }
let next = old.replace("import './Dashboard.css';", "import FleetGoogleMap from '../components/maps/FleetGoogleMap';\nimport './Dashboard.css';");
next = next.replace(/function markerPosition\([\s\S]*?(?=function formatGpsUpdate\()/, '');
next = next.replace('  const [zoom, setZoom] = useState(1);\n', '');
next = next.replace(/  function updateZoom\(nextZoom\) \{[\s\S]*?\n  \}\n\n(?=  return \()/, '');
const first = next.indexOf('          <div className="dashboard-map-toolbar">');
const last = next.indexOf('          <div className="dashboard-map-legend"', first);
if (first < 0 || last < first) { console.error('Map region not detected. No changes made.'); process.exit(1); }
next = next.slice(0, first) + `          <FleetGoogleMap
            vehicles={vehicles}
            alerts={dashboard.alerts || []}
            selectedVehicleId={selectedVehicle?.id}
            onSelectVehicle={setSelectedVehicleId}
            dataStatus={dashboard.status}
            demoMode={isDemoMode}
          />
` + next.slice(last);
if (!next.includes('<FleetGoogleMap') || next.includes('dashboard-map-art') || next.includes('function markerPosition(')) {
  console.error('Patch validation failed. No changes made.'); process.exit(1);
}
const oldCss = fs.readFileSync(css, 'utf8');
const newCss = oldCss.includes('/* G-FLEET Google Maps layout override */') ? oldCss : oldCss + `
/* G-FLEET Google Maps layout override */
.dashboard-grid { grid-template-columns: minmax(0,1fr); }
.dashboard-map-card, .dashboard-detail-card { min-width: 0; }
`;
fs.writeFileSync(dash + '.phase3-backup', old, 'utf8');
fs.writeFileSync(css + '.phase3-backup', oldCss, 'utf8');
fs.writeFileSync(dash, next, 'utf8');
fs.writeFileSync(css, newCss, 'utf8');
console.log('Phase 3 Google Maps dashboard patch applied. Backups saved with .phase3-backup suffix.');

const { test } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const setupProxy = require('./src/setupProxy');
const { createApiServer } = require('./server');

async function listen(server) {
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  return server.address().port;
}

async function close(server) {
  await new Promise((resolve) => {
    server.close(resolve);
    server.closeAllConnections();
  });
}

test('development API proxy honors the selected staging backend target', async (t) => {
  const originalTarget = process.env.GFLEET_API_TARGET;
  const backend = createApiServer({ env: {} });
  const backendPort = await listen(backend);
  process.env.GFLEET_API_TARGET = `http://127.0.0.1:${backendPort}`;

  let proxyMiddleware;
  setupProxy({
    use(path, middleware) {
      assert.equal(path, '/api');
      proxyMiddleware = middleware;
    },
  });
  const frontendProxy = http.createServer((request, response) => {
    proxyMiddleware(request, response, () => {
      response.writeHead(404);
      response.end();
    });
  });
  const frontendPort = await listen(frontendProxy);
  t.after(async () => {
    if (originalTarget === undefined) delete process.env.GFLEET_API_TARGET;
    else process.env.GFLEET_API_TARGET = originalTarget;
    await close(frontendProxy);
    await close(backend);
  });

  const response = await fetch(`http://127.0.0.1:${frontendPort}/api/health`, {
    headers: { Connection: 'close' },
  });
  assert.equal(response.status, 200);
  assert.deepEqual((await response.json()).data, { status: 'ok' });
});

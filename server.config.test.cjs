const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createApiServer, resolveSupabaseConfig, getEnvironmentFile, isolateStagingEnvironment } = require('./server');

const STAGING_REF = 'aoeyobbowvqcqaspeskj';
const STAGING_URL = `https://${STAGING_REF}.supabase.co`;
const PUBLISHABLE_KEY = 'sb_publishable_configuration_test_key';
const LEGACY_ANON_KEY = 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.signature';

test('prefers a configured publishable key over the legacy anon key', () => {
  const config = resolveSupabaseConfig({
    SUPABASE_URL: STAGING_URL,
    SUPABASE_PUBLISHABLE_KEY: PUBLISHABLE_KEY,
    SUPABASE_ANON_KEY: LEGACY_ANON_KEY,
  });
  assert.equal(config.valid, true);
  assert.equal(config.apiKeyKind, 'publishable');
  assert.equal(config.apiKey, PUBLISHABLE_KEY);
});

test('retains legacy anon JWT compatibility when no publishable key is set', () => {
  const config = resolveSupabaseConfig({ SUPABASE_URL: STAGING_URL, SUPABASE_ANON_KEY: LEGACY_ANON_KEY });
  assert.equal(config.valid, true);
  assert.equal(config.apiKeyKind, 'legacy-anon');
  assert.equal(config.apiKey, LEGACY_ANON_KEY);
});

test('fails closed on a malformed configured publishable key instead of silently falling back', () => {
  const config = resolveSupabaseConfig({
    SUPABASE_URL: STAGING_URL,
    SUPABASE_PUBLISHABLE_KEY: 'malformed-publishable-value',
    SUPABASE_ANON_KEY: LEGACY_ANON_KEY,
  });
  assert.equal(config.valid, false);
  assert.equal(config.apiKey, '');
});

test('does not fall back to process credentials when the supplied environment lacks a key', () => {
  const config = resolveSupabaseConfig({ SUPABASE_URL: STAGING_URL });
  assert.equal(config.valid, false);
  assert.equal(config.apiKey, '');
});

test('rejects staging URL and project-ref mismatches', () => {
  const config = resolveSupabaseConfig({
    GFLEET_ENV: 'staging',
    GFLEET_STAGING_PROJECT_REF: 'different-project-ref',
    SUPABASE_URL: STAGING_URL,
    SUPABASE_PUBLISHABLE_KEY: PUBLISHABLE_KEY,
  });
  assert.equal(config.valid, false);
});

test('staging and production select separate environment files', () => {
  assert.equal(getEnvironmentFile('staging'), '.env.staging.local');
  assert.equal(getEnvironmentFile('production'), '.env.server');
  assert.equal(getEnvironmentFile(''), '.env.server');
  assert.throws(() => getEnvironmentFile('unknown'));
});

test('staging server configuration is built only from its dedicated file', () => {
  const env = isolateStagingEnvironment({
    GFLEET_ENV: 'staging',
    GFLEET_STAGING_PROJECT_REF: STAGING_REF,
    SUPABASE_URL: STAGING_URL,
    SUPABASE_PUBLISHABLE_KEY: PUBLISHABLE_KEY,
    BOOKING_ENGINE_ENABLED: 'false',
    PORT: '4001',
  });
  assert.equal(env.SUPABASE_URL, STAGING_URL);
  assert.equal(env.SUPABASE_PUBLISHABLE_KEY, PUBLISHABLE_KEY);
  assert.equal(env.SUPABASE_ANON_KEY, undefined);
  assert.equal(env.BOOKING_ENGINE_ENABLED, 'false');
  assert.equal(env.GFLEET_STAGING_PROJECT_REF, STAGING_REF);
  assert.equal(env.PORT, '4001');
  assert.equal(env.SUPABASE_SERVICE_ROLE_KEY, undefined);
});

test('publishable key is sent only as apikey while the caller JWT stays in Authorization', async (t) => {
  const seen = [];
  const fetchImpl = async (url, options) => {
    seen.push({ url: String(url), headers: options.headers });
    if (String(url).endsWith('/auth/v1/user')) {
      return new Response(JSON.stringify({ id: '123e4567-e89b-42d3-a456-426614174000' }), { status: 200 });
    }
    if (String(url).includes('/rest/v1/USERS?')) {
      return new Response(JSON.stringify([{
        user_id: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
        auth_user_id: '123e4567-e89b-42d3-a456-426614174000',
        role: 'admin',
        is_active: true,
      }]), { status: 200 });
    }
    return new Response('{}', { status: 404 });
  };
  const server = createApiServer({
    env: {
      GFLEET_ENV: 'staging',
      GFLEET_STAGING_PROJECT_REF: STAGING_REF,
      SUPABASE_URL: STAGING_URL,
      SUPABASE_PUBLISHABLE_KEY: PUBLISHABLE_KEY,
    },
    fetchImpl,
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));

  const response = await fetch(`http://127.0.0.1:${server.address().port}/api/session`, {
    headers: { Authorization: 'Bearer caller-user-access-token' },
  });
  assert.equal(response.status, 200);
  assert.equal(seen.length, 2);
  for (const request of seen) {
    assert.equal(new URL(request.url).hostname, `${STAGING_REF}.supabase.co`);
    assert.equal(request.headers.apikey, PUBLISHABLE_KEY);
    assert.equal(request.headers.Authorization, 'Bearer caller-user-access-token');
  }
});

test('missing API key fails closed without making upstream requests', async (t) => {
  let calls = 0;
  const server = createApiServer({
    env: { SUPABASE_URL: STAGING_URL },
    fetchImpl: async () => { calls += 1; return new Response('{}', { status: 200 }); },
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const response = await fetch(`http://127.0.0.1:${server.address().port}/api/session`, {
    headers: { Authorization: 'Bearer caller-user-access-token' },
  });
  assert.equal(response.status, 503);
  assert.equal(calls, 0);
});

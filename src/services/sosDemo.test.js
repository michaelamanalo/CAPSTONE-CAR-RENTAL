import { createDemoSos, isSosPreviewEnabled, readDemoSos, SOS_DEMO_STORAGE_KEY, writeDemoSos } from './sosDemo';

test('SOS preview requires development and the exact opt-in flag', () => {
  expect(isSosPreviewEnabled({ nodeEnv: 'development', flag: 'true' })).toBe(true);
  expect(isSosPreviewEnabled({ nodeEnv: 'development', flag: 'TRUE' })).toBe(false);
  expect(isSosPreviewEnabled({ nodeEnv: 'production', flag: 'true' })).toBe(false);
  expect(isSosPreviewEnabled({ nodeEnv: 'test', flag: 'true' })).toBe(false);
});

test('creates and restores only the local fictional alert lifecycle', () => {
  const storage = { value: null, getItem() { return this.value; }, setItem(key, value) { expect(key).toBe(SOS_DEMO_STORAGE_KEY); this.value = value; } };
  const alert = createDemoSos('2026-12-03T00:00:00.000Z');
  expect(alert).toMatchObject({ id: 'SOS-DEMO-001', customerName: 'Mika Demo', acknowledged: false, resolved: false });
  writeDemoSos(storage, alert);
  expect(readDemoSos(storage)).toEqual(alert);
  storage.value = '{bad';
  expect(readDemoSos(storage)).toBeNull();
});

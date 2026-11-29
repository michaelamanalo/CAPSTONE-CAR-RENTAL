describe('demo mode selection', () => {
  const originalNodeEnv = process.env.NODE_ENV;
  const originalDemoMode = process.env.REACT_APP_DEMO_MODE;

  afterEach(() => {
    process.env.NODE_ENV = originalNodeEnv;
    if (originalDemoMode === undefined) {
      delete process.env.REACT_APP_DEMO_MODE;
    } else {
      process.env.REACT_APP_DEMO_MODE = originalDemoMode;
    }
  });

  test('keeps development demo mode as the default', () => {
    process.env.NODE_ENV = 'development';
    delete process.env.REACT_APP_DEMO_MODE;
    jest.isolateModules(() => {
      expect(require('./demoMode').isDemoMode).toBe(true);
    });
  });

  test('allows explicit staging configuration to disable development demo mode', () => {
    process.env.NODE_ENV = 'development';
    process.env.REACT_APP_DEMO_MODE = 'false';
    jest.isolateModules(() => {
      expect(require('./demoMode').isDemoMode).toBe(false);
    });
  });
});

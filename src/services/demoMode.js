const configuredDemoMode = process.env.REACT_APP_DEMO_MODE;

export const isDemoMode = configuredDemoMode === undefined
  ? process.env.NODE_ENV === 'development'
  : configuredDemoMode === 'true';

export const DEMO_DATA_EVENT = 'sgt-demo-data-change';

import React from 'react';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { SosDemoProvider, useSosDemo } from './SosDemoContext';

function Controls() {
  const sos = useSosDemo();
  return <div><span>{sos.latestAlert?.id || 'none'}</span><button onClick={sos.simulateSos}>simulate</button><button onClick={sos.acknowledgeSos}>ack</button><button onClick={sos.toggleMute}>mute</button><button onClick={sos.enableSound}>enable sound</button><span>{sos.latestAlert?.acknowledged ? 'acknowledged' : 'unacknowledged'}</span><span>{sos.soundMuted ? 'muted' : 'unmuted'}</span></div>;
}

beforeEach(() => { process.env.NODE_ENV = 'test'; delete process.env.REACT_APP_SOS_PREVIEW; window.sessionStorage.clear(); });

test('simulated SOS is shared, session-restored, and acknowledgment keeps the alert unresolved', async () => {
  const previous = process.env.REACT_APP_SOS_PREVIEW;
  const previousNodeEnv = process.env.NODE_ENV;
  process.env.NODE_ENV = 'development';
  process.env.REACT_APP_SOS_PREVIEW = 'true';
  window.sessionStorage.clear();
  const view = render(<SosDemoProvider><Controls /></SosDemoProvider>);
  fireEvent.click(screen.getByText('simulate'));
  expect(await screen.findByText('SOS-DEMO-001')).toBeInTheDocument();
  fireEvent.click(screen.getByText('ack'));
  expect(screen.getByText('acknowledged')).toBeInTheDocument();
  view.unmount();
  render(<SosDemoProvider><Controls /></SosDemoProvider>);
  expect(screen.getByText('SOS-DEMO-001')).toBeInTheDocument();
  expect(screen.getByText('acknowledged')).toBeInTheDocument();
  expect(window.sessionStorage.length).toBe(1);
  if (previous === undefined) delete process.env.REACT_APP_SOS_PREVIEW; else process.env.REACT_APP_SOS_PREVIEW = previous;
  process.env.NODE_ENV = previousNodeEnv;
});

test('simulator is absent while preview is disabled', () => {
  render(<SosDemoProvider><Controls /></SosDemoProvider>);
  expect(screen.getByText('none')).toBeInTheDocument();
});

test('explicit sound enable starts one loop and acknowledgment stops it without resolving the alert', async () => {
  const oldEnv = process.env.NODE_ENV;
  const oldFlag = process.env.REACT_APP_SOS_PREVIEW;
  const originalAudio = window.AudioContext;
  const oscillator = { connect: jest.fn(), start: jest.fn(), stop: jest.fn(), frequency: { value: 0 }, type: 'sine' };
  const gain = { connect: jest.fn(), gain: { value: 0 } };
  const audio = { destination: {}, resume: jest.fn(async () => {}), createOscillator: jest.fn(() => oscillator), createGain: jest.fn(() => gain), close: jest.fn(async () => {}) };
  window.AudioContext = jest.fn(() => audio);
  process.env.NODE_ENV = 'development';
  process.env.REACT_APP_SOS_PREVIEW = 'true';
  try {
    render(<SosDemoProvider><Controls /></SosDemoProvider>);
    fireEvent.click(screen.getByText('simulate'));
    fireEvent.click(screen.getByText('enable sound'));
    await waitFor(() => expect(audio.createOscillator).toHaveBeenCalledTimes(1));
    fireEvent.click(screen.getByText('simulate'));
    expect(audio.createOscillator).toHaveBeenCalledTimes(1);
    fireEvent.click(screen.getByText('ack'));
    expect(await screen.findByText('acknowledged')).toBeInTheDocument();
    expect(screen.getByText('SOS-DEMO-001')).toBeInTheDocument();
    expect(oscillator.stop).toHaveBeenCalled();
  } finally {
    if (originalAudio === undefined) delete window.AudioContext; else window.AudioContext = originalAudio;
    if (oldEnv === undefined) delete process.env.NODE_ENV; else process.env.NODE_ENV = oldEnv;
    if (oldFlag === undefined) delete process.env.REACT_APP_SOS_PREVIEW; else process.env.REACT_APP_SOS_PREVIEW = oldFlag;
  }
});

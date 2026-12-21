import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { createDemoSos, isSosPreviewEnabled, readDemoSos, writeDemoSos } from '../services/sosDemo';
import { startSosAlarm } from '../services/sosDemoAudio';

const SosDemoContext = createContext(null);

function sessionStorageOrNull() {
  try { return typeof window === 'undefined' ? null : window.sessionStorage; } catch { return null; }
}

export function SosDemoProvider({ children }) {
  const enabled = isSosPreviewEnabled({ nodeEnv: process.env.NODE_ENV, flag: process.env.REACT_APP_SOS_PREVIEW });
  const [latestAlert, setLatestAlert] = useState(() => enabled ? readDemoSos(sessionStorageOrNull()) : null);
  const [soundReady, setSoundReady] = useState(false);
  const [soundMuted, setSoundMuted] = useState(false);
  const [soundStatus, setSoundStatus] = useState(enabled ? 'Sound is off until enabled.' : 'SOS preview is disabled.');
  const audioRef = useRef(null);
  const stopAlarmRef = useRef(null);

  const persist = useCallback(alert => {
    setLatestAlert(alert);
    if (enabled) writeDemoSos(sessionStorageOrNull(), alert);
  }, [enabled]);

  const simulateSos = useCallback(() => {
    if (!enabled || latestAlert) return;
    persist(createDemoSos());
  }, [enabled, latestAlert, persist]);

  const acknowledgeSos = useCallback(() => {
    if (!enabled || !latestAlert || latestAlert.acknowledged) return;
    persist({ ...latestAlert, acknowledged: true, acknowledgedAt: new Date().toISOString() });
    setSoundMuted(true);
  }, [enabled, latestAlert, persist]);

  const enableSound = useCallback(async () => {
    if (!enabled) return;
    const AudioCtor = typeof window !== 'undefined' && (window.AudioContext || window.webkitAudioContext);
    if (!AudioCtor) { setSoundStatus('Audio is unavailable in this browser. Visual SOS remains enabled.'); return; }
    try {
      if (!audioRef.current) audioRef.current = new AudioCtor();
      await audioRef.current.resume();
      setSoundReady(true);
      setSoundMuted(false);
      setSoundStatus('SOS sound enabled. It will play for an unacknowledged demo alert.');
    } catch {
      setSoundStatus('Browser blocked SOS audio. Visual SOS remains enabled.');
    }
  }, [enabled]);

  const toggleMute = useCallback(() => {
    if (!enabled) return;
    setSoundMuted(value => !value);
    setSoundStatus(soundMuted ? 'SOS sound unmuted.' : 'SOS sound muted.');
  }, [enabled, soundMuted]);

  useEffect(() => {
    if (!enabled || !soundReady || soundMuted || !latestAlert || latestAlert.acknowledged || latestAlert.resolved) return undefined;
    try {
      if (!stopAlarmRef.current) stopAlarmRef.current = startSosAlarm(audioRef.current);
      setSoundStatus('SOS alarm is playing for the unacknowledged demo alert.');
    } catch {
      setSoundStatus('SOS audio could not start. Visual SOS remains enabled.');
    }
    return () => { stopAlarmRef.current?.(); stopAlarmRef.current = null; };
  }, [enabled, soundReady, soundMuted, latestAlert]);

  useEffect(() => () => {
    stopAlarmRef.current?.();
    if (audioRef.current && typeof audioRef.current.close === 'function') audioRef.current.close().catch(() => {});
  }, []);

  const value = useMemo(() => ({
    enabled, alerts: enabled && latestAlert ? [latestAlert] : [], latestAlert: enabled ? latestAlert : null,
    simulateSos, acknowledgeSos, soundEnabled: soundReady, soundMuted, soundStatus, enableSound, toggleMute,
  }), [enabled, latestAlert, simulateSos, acknowledgeSos, soundReady, soundMuted, soundStatus, enableSound, toggleMute]);

  return <SosDemoContext.Provider value={value}>{children}</SosDemoContext.Provider>;
}

export function useSosDemo() {
  const context = useContext(SosDemoContext);
  if (!context) throw new Error('useSosDemo must be used within SosDemoProvider');
  return context;
}

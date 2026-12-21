export function startSosAlarm(audioContext) {
  let stopped = false;
  let activeOscillator = null;
  const playPulse = () => {
    if (stopped) return;
    const oscillator = audioContext.createOscillator();
    const gain = audioContext.createGain();
    activeOscillator = oscillator;
    oscillator.type = 'sawtooth';
    oscillator.frequency.value = 880;
    gain.gain.value = 0.08;
    oscillator.connect(gain);
    gain.connect(audioContext.destination);
    oscillator.start();
    setTimeout(() => {
      try { oscillator.stop(); } catch { /* already stopped */ }
      if (activeOscillator === oscillator) activeOscillator = null;
    }, 240);
  };
  playPulse();
  const timer = setInterval(playPulse, 1800);
  return () => {
    if (stopped) return;
    stopped = true;
    clearInterval(timer);
    if (activeOscillator) {
      try { activeOscillator.stop(); } catch { /* already stopped */ }
      activeOscillator = null;
    }
  };
}

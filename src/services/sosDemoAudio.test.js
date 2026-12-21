import { startSosAlarm } from './sosDemoAudio';

test('one repeating alarm loop stops its timer and active oscillator', () => {
  jest.useFakeTimers();
  const oscillator = { connect: jest.fn(), start: jest.fn(), stop: jest.fn(), frequency: { value: 0 }, onended: null };
  const gain = { connect: jest.fn(), gain: { value: 0 } };
  const context = { destination: {}, createOscillator: jest.fn(() => oscillator), createGain: jest.fn(() => gain) };
  const stop = startSosAlarm(context);
  expect(context.createOscillator).toHaveBeenCalledTimes(1);
  jest.advanceTimersByTime(1800);
  expect(context.createOscillator).toHaveBeenCalledTimes(2);
  stop();
  jest.advanceTimersByTime(1800);
  expect(context.createOscillator).toHaveBeenCalledTimes(2);
  expect(oscillator.stop).toHaveBeenCalled();
  jest.useRealTimers();
});

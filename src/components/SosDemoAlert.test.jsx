import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { SosDemoProvider } from '../context/SosDemoContext';
import Navbar from './Navbar/Navbar';
import SosDemoAlert from './SosDemoAlert';

beforeEach(() => { process.env.NODE_ENV = 'test'; delete process.env.REACT_APP_SOS_PREVIEW; });

test('Alerts and navbar share one labeled demo SOS and acknowledgment silences its status', () => {
  const oldFlag = process.env.REACT_APP_SOS_PREVIEW;
  process.env.NODE_ENV = 'development';
  process.env.REACT_APP_SOS_PREVIEW = 'true';
  render(<MemoryRouter><SosDemoProvider><><Navbar /><SosDemoAlert /></></SosDemoProvider></MemoryRouter>);
  fireEvent.click(screen.getByRole('button', { name: 'Simulate SOS (Demo)' }));
  expect(screen.getAllByText('SOS-DEMO-001').length).toBeGreaterThan(0);
  expect(screen.getByRole('link', { name: /Demo SOS emergency/i })).toHaveAttribute('href', '/notifications');
  expect(screen.getByRole('heading', { name: 'SOS EMERGENCY' })).toBeInTheDocument();
  fireEvent.click(screen.getByRole('button', { name: 'Mute SOS sound' }));
  expect(screen.getByRole('button', { name: 'Unmute SOS sound' })).toHaveAttribute('aria-pressed', 'true');
  fireEvent.click(screen.getByRole('button', { name: 'Enable SOS Sound' }));
  expect(screen.getByRole('status')).toHaveTextContent('Audio is unavailable in this browser. Visual SOS remains enabled.');
  fireEvent.click(screen.getByRole('button', { name: 'Acknowledge Demo SOS' }));
  expect(screen.getByText('Acknowledged for this preview')).toBeInTheDocument();
  expect(screen.getByRole('heading', { name: 'SOS EMERGENCY' })).toBeInTheDocument();
  if (oldFlag === undefined) delete process.env.REACT_APP_SOS_PREVIEW; else process.env.REACT_APP_SOS_PREVIEW = oldFlag;
});

test('disabled preview does not show simulator, SOS banner, or navbar emergency link', () => {
  render(<MemoryRouter><SosDemoProvider><><Navbar /><SosDemoAlert /></></SosDemoProvider></MemoryRouter>);
  expect(screen.queryByRole('button', { name: 'Simulate SOS (Demo)' })).not.toBeInTheDocument();
  expect(screen.queryByRole('link', { name: /Demo SOS emergency/i })).not.toBeInTheDocument();
});

import React from 'react';
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import Sidebar from './Sidebar';

jest.mock('../../context/AuthContext', () => ({ useAuth: () => ({ logout: jest.fn() }) }));

test('places Bookings immediately after Vehicles and marks its route active', () => {
  render(<MemoryRouter initialEntries={['/bookings']}><Sidebar /></MemoryRouter>);
  const links = screen.getAllByRole('link');
  const names = links.map(link => link.textContent.trim());
  expect(names.indexOf('Bookings')).toBe(names.indexOf('Vehicles') + 1);
  expect(screen.getByRole('link', { name: 'Bookings' })).toHaveClass('sidebar-link--active');
});

test('offers a Messages route in the staff navigation', () => {
  render(<MemoryRouter initialEntries={['/messages']}><Sidebar /></MemoryRouter>);

  expect(screen.getByRole('link', { name: 'Messages' })).toHaveAttribute('href', '/messages');
  expect(screen.getByRole('link', { name: 'Messages' })).toHaveClass('sidebar-link--active');
});

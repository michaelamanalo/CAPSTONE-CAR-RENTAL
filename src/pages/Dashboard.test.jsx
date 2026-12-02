import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter, Outlet, Route, Routes } from 'react-router-dom';
import Dashboard from './Dashboard';

jest.mock('../components/maps/FleetOpenStreetMap', () => () => null);

const snapshot = {
  status: 'loaded',
  alerts: [],
  vehicles: [
    { id: 'v-1', model: 'Toyota Vios', plate: 'ABC-123', vehicleType: 'Sedan', status: 'Available', lat: 8.15, lng: 125.12, recordedAt: '2026-11-30T02:00:00Z' },
    { id: 'v-2', model: 'Honda Civic', plate: 'XYZ-789', vehicleType: 'Sedan', status: 'Rented', lat: 8.16, lng: 125.13, recordedAt: '2026-11-30T02:05:00Z' },
    { id: 'v-3', model: 'Nissan Navara', plate: 'DEF-456', vehicleType: 'Pickup', status: 'Available', lat: null, lng: null, recordedAt: null },
  ],
};

function renderDashboard() {
  return render(<MemoryRouter initialEntries={['/']}>
    <Routes>
      <Route path="/" element={<Outlet context={snapshot}/> }>
        <Route index element={<Dashboard/>}/>
      </Route>
    </Routes>
  </MemoryRouter>);
}

test('search and status filters narrow the vehicle list', () => {
  renderDashboard();

  fireEvent.change(screen.getByRole('searchbox', { name: 'Search vehicle, model, or plate' }), { target: { value: 'Honda' } });
  expect(screen.getByRole('option', { name: /Honda Civic/ })).toBeInTheDocument();
  expect(screen.queryByRole('option', { name: /Toyota Vios/ })).not.toBeInTheDocument();

  fireEvent.change(screen.getByLabelText('Filter by status'), { target: { value: 'available' } });
  expect(screen.queryByRole('option', { name: /Honda Civic/ })).not.toBeInTheDocument();
});

test('vehicles without coordinates appear as No GPS data when the GPS-only filter is off', () => {
  renderDashboard();

  expect(screen.queryByRole('option', { name: /Nissan Navara/ })).not.toBeInTheDocument();
  fireEvent.click(screen.getByRole('checkbox', { name: 'GPS-enabled vehicles only' }));

  expect(screen.getByRole('option', { name: /Nissan Navara/ })).toHaveTextContent('No GPS data');
});

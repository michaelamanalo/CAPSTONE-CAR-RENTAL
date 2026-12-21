import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import Messages from './Messages';

const originalFetch = global.fetch;

beforeEach(() => {
  global.fetch = jest.fn();
});

afterEach(() => {
  if (originalFetch) global.fetch = originalFetch;
  else delete global.fetch;
});

function renderMessages() {
  return render(<MemoryRouter initialEntries={['/messages']}>
    <Routes><Route path="/messages" element={<Messages />} /></Routes>
  </MemoryRouter>);
}

test('renders a clearly labeled demo inbox and an empty thread prompt', () => {
  renderMessages();

  expect(screen.getByRole('heading', { name: 'Messages' })).toBeInTheDocument();
  expect(screen.getByText('Demo / Preview')).toBeInTheDocument();
  expect(screen.getByText('Choose a conversation to view the preview.')).toBeInTheDocument();
  expect(screen.getByRole('searchbox', { name: 'Search conversations' })).toBeInTheDocument();
});

test('selecting a conversation shows its messages and clears its unread count', () => {
  renderMessages();

  fireEvent.click(screen.getByRole('button', { name: /Ava Demo.*2 unread/i }));

  expect(screen.getByRole('heading', { name: 'Ava Demo' })).toBeInTheDocument();
  expect(screen.getByText('Hi, I submitted a booking request yesterday.')).toBeInTheDocument();
  expect(screen.queryByText('2')).not.toBeInTheDocument();
  expect(screen.getByRole('button', { name: 'Back to conversations' })).toBeInTheDocument();
});

test('search filters customers by message preview and has an empty result state', () => {
  renderMessages();
  const search = screen.getByRole('searchbox', { name: 'Search conversations' });

  fireEvent.change(search, { target: { value: 'pick up' } });
  expect(screen.getByRole('button', { name: /Leo Demo/i })).toBeInTheDocument();
  expect(screen.queryByRole('button', { name: /Ava Demo/i })).not.toBeInTheDocument();

  fireEvent.change(search, { target: { value: 'not in the inbox' } });
  expect(screen.getByText('No conversations match your search.')).toBeInTheDocument();
});

test('sending a preview message updates the thread without making a network request', () => {
  renderMessages();
  fireEvent.click(screen.getByRole('button', { name: /Ava Demo.*2 unread/i }));
  fireEvent.change(screen.getByRole('textbox', { name: 'Write a demo reply' }), {
    target: { value: 'I will check the booking for you.' },
  });
  fireEvent.click(screen.getByRole('button', { name: 'Send preview message' }));

  expect(screen.getAllByText('I will check the booking for you.')).toHaveLength(2);
  expect(screen.getByText('Saved in this preview. Nothing was sent.')).toBeInTheDocument();
  expect(global.fetch).not.toHaveBeenCalled();
});

test('back to conversations returns to the list and whitespace cannot be sent', () => {
  renderMessages();
  fireEvent.click(screen.getByRole('button', { name: /Ava Demo.*2 unread/i }));
  const composer = screen.getByRole('textbox', { name: 'Write a demo reply' });
  fireEvent.change(composer, { target: { value: '   ' } });
  expect(screen.getByRole('button', { name: 'Send preview message' })).toBeDisabled();

  fireEvent.click(screen.getByRole('button', { name: 'Back to conversations' }));
  expect(screen.getByText('Choose a conversation to view the preview.')).toBeInTheDocument();
  expect(global.fetch).not.toHaveBeenCalled();
});

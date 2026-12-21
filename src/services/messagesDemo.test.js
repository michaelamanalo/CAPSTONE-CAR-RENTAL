import {
  addDemoMessage,
  createSeedConversations,
  markConversationRead,
  searchConversations,
} from './messagesDemo';

test('returns fresh fictional conversations so edits do not leak into later previews', () => {
  const first = createSeedConversations();
  first[0].messages[0].text = 'Edited locally';

  const next = createSeedConversations();
  expect(next).toHaveLength(4);
  expect(next[0].messages[0].text).not.toBe('Edited locally');
  expect(next.every(conversation => conversation.customerName.endsWith('Demo'))).toBe(true);
});

test('search matches fictional customer names and latest previews without case sensitivity', () => {
  const conversations = createSeedConversations();

  expect(searchConversations(conversations, 'pick up').map(item => item.id)).toEqual(['demo-pickup']);
  expect(searchConversations(conversations, 'AVA DEMO').map(item => item.id)).toEqual(['demo-confirmation']);
});

test('opening a conversation marks its incoming messages read and clears only its unread count', () => {
  const conversations = createSeedConversations();

  const result = markConversationRead(conversations, 'demo-confirmation');

  expect(result[0].unreadCount).toBe(0);
  expect(result[0].messages.filter(message => message.sender === 'customer').every(message => message.read)).toBe(true);
  expect(result[1].unreadCount).toBe(1);
  expect(conversations[0].unreadCount).toBe(2);
});

test('adds a local staff preview message and updates conversation preview and time', () => {
  const conversations = createSeedConversations();
  const timestamp = '2026-12-03T07:30:00.000Z';

  const result = addDemoMessage(conversations, 'demo-confirmation', '  I will check that for you.  ', timestamp);

  expect(result[0].messages.at(-1)).toMatchObject({
    sender: 'staff',
    text: 'I will check that for you.',
    timestamp,
    delivery: 'preview',
  });
  expect(result[0].lastMessagePreview).toBe('I will check that for you.');
  expect(result[0].updatedAt).toBe(timestamp);
  expect(conversations[0].messages).toHaveLength(2);
});

test('does not add an empty or whitespace-only preview message', () => {
  const conversations = createSeedConversations();

  expect(addDemoMessage(conversations, 'demo-confirmation', '   ')).toBe(conversations);
});

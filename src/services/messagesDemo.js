const SEED_CONVERSATIONS = [
  {
    id: 'demo-confirmation',
    customerName: 'Ava Demo',
    customerInitials: 'AD',
    bookingLabel: 'BK-DEMO-201',
    vehicleLabel: 'Toyota Vios Demo',
    unreadCount: 2,
    updatedAt: '2026-12-03T06:40:00.000Z',
    lastMessagePreview: 'Could you confirm my booking?',
    messages: [
      { id: 'demo-confirmation-1', sender: 'customer', text: 'Hi, I submitted a booking request yesterday.', timestamp: '2026-12-03T06:32:00.000Z', read: false },
      { id: 'demo-confirmation-2', sender: 'customer', text: 'Could you confirm my booking?', timestamp: '2026-12-03T06:40:00.000Z', read: false },
    ],
  },
  {
    id: 'demo-pickup',
    customerName: 'Leo Demo',
    customerInitials: 'LD',
    bookingLabel: 'BK-DEMO-202',
    vehicleLabel: 'Honda City Demo',
    unreadCount: 1,
    updatedAt: '2026-12-03T05:55:00.000Z',
    lastMessagePreview: 'Where should I pick up the vehicle?',
    messages: [
      { id: 'demo-pickup-1', sender: 'customer', text: 'Where should I pick up the vehicle?', timestamp: '2026-12-03T05:55:00.000Z', read: false },
    ],
  },
  {
    id: 'demo-return',
    customerName: 'Nina Demo',
    customerInitials: 'ND',
    bookingLabel: 'BK-DEMO-203',
    vehicleLabel: 'Mitsubishi Xpander Demo',
    unreadCount: 0,
    updatedAt: '2026-12-02T10:15:00.000Z',
    lastMessagePreview: 'Can I clarify the return time?',
    messages: [
      { id: 'demo-return-1', sender: 'staff', text: 'Your return is scheduled for 10:00 AM.', timestamp: '2026-12-02T10:08:00.000Z', read: true },
      { id: 'demo-return-2', sender: 'customer', text: 'Can I clarify the return time?', timestamp: '2026-12-02T10:15:00.000Z', read: true },
    ],
  },
  {
    id: 'demo-availability',
    customerName: 'Omar Demo',
    customerInitials: 'OD',
    bookingLabel: null,
    vehicleLabel: null,
    unreadCount: 0,
    updatedAt: '2026-12-02T07:20:00.000Z',
    lastMessagePreview: 'Do you have a vehicle available this weekend?',
    messages: [
      { id: 'demo-availability-1', sender: 'customer', text: 'Do you have a vehicle available this weekend?', timestamp: '2026-12-02T07:20:00.000Z', read: true },
    ],
  },
];

export function createSeedConversations() {
  return SEED_CONVERSATIONS.map(conversation => ({
    ...conversation,
    messages: conversation.messages.map(message => ({ ...message })),
  }));
}

export function searchConversations(conversations, query) {
  const normalized = String(query || '').trim().toLocaleLowerCase();
  if (!normalized) return conversations;
  return conversations.filter(conversation => (
    conversation.customerName.toLocaleLowerCase().includes(normalized)
    || conversation.lastMessagePreview.toLocaleLowerCase().includes(normalized)
  ));
}

export function markConversationRead(conversations, conversationId) {
  return conversations.map(conversation => {
    if (conversation.id !== conversationId) return conversation;
    return {
      ...conversation,
      unreadCount: 0,
      messages: conversation.messages.map(message => (
        message.sender === 'customer' ? { ...message, read: true } : message
      )),
    };
  });
}

export function addDemoMessage(conversations, conversationId, text, timestamp = new Date().toISOString()) {
  const trimmed = String(text || '').trim();
  if (!trimmed || !conversations.some(conversation => conversation.id === conversationId)) return conversations;
  return conversations.map(conversation => {
    if (conversation.id !== conversationId) return conversation;
    const message = {
      id: `demo-staff-${Date.now()}-${conversation.messages.length}`,
      sender: 'staff',
      text: trimmed,
      timestamp,
      read: false,
      delivery: 'preview',
    };
    return {
      ...conversation,
      unreadCount: 0,
      updatedAt: timestamp,
      lastMessagePreview: trimmed,
      messages: [...conversation.messages, message],
    };
  });
}

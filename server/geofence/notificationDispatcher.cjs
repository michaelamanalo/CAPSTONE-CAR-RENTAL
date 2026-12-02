class MockNotificationProvider {
  constructor(channel) { this.channel = channel; this.records = []; }
  async send(notification) {
    const record = { ...notification, channel: this.channel, status: 'sent', deliveryResult: 'mock_accepted', attempts: 1, sentAt: new Date().toISOString() };
    this.records.push(record);
    return record;
  }
}

class NotificationDispatcher {
  constructor({ webProvider = new MockNotificationProvider('web'), mobileProvider = new MockNotificationProvider('mobile'), maxAttempts = 3, escalationPolicy = { remindersEnabled: false } } = {}) {
    this.webProvider = webProvider; this.mobileProvider = mobileProvider; this.idempotency = new Set(); this.queue = [];
    this.maxAttempts = Math.max(1, Math.floor(maxAttempts)); this.escalationPolicy = { ...escalationPolicy };
  }

  async dispatch(event, { staffRecipients = [], booking = null, customer = null, vehicle = null } = {}) {
    const eligibleStaff = staffRecipients.filter(user => ['admin', 'staff'].includes(user?.role) && user.active !== false);
    const eligibleCustomer = booking?.status === 'Active' && booking.customerId
      && customer?.id === booking.customerId && customer.role === 'customer' && customer.active !== false ? [customer] : [];
    const targets = [
      ...eligibleStaff.map(user => ({ user, channel: 'web' })),
      ...eligibleCustomer.map(user => ({ user, channel: 'mobile' })),
    ];
    const deliveries = [];
    for (const { user, channel } of targets) {
      const key = `${event.incident.id}:${event.type}:${channel}:${user.id}`;
      if (this.idempotency.has(key)) continue;
      this.idempotency.add(key);
      const notification = {
        id: `demo-notice-${this.queue.length + 1}`, eventId: event.id, incidentId: event.incident.id,
        eventType: event.type, channel, recipientId: user.id, title: channel === 'mobile' ? 'Geofence Boundary Alert' : 'Geofence violation',
        message: channel === 'mobile' ? 'Your rented vehicle has exited its permitted service area. Please return to the authorized area or contact SGT Car Rentals.'
          : `${vehicle?.label || 'Demo vehicle'} · ${vehicle?.plate || 'DEMO-001'} · ${event.incident.violationType.replaceAll('_', ' ')}.`,
        label: 'DEMO', demo: true, status: 'queued',
      };
      this.queue.push(notification);
      const provider = channel === 'web' ? this.webProvider : this.mobileProvider;
      let result;
      let attempts = 0;
      while (attempts < this.maxAttempts && !result) {
        attempts += 1;
        try { result = await provider.send({ ...notification, attempt: attempts }); }
        catch (error) {
          if (attempts === this.maxAttempts) result = { ...notification, channel, status: 'failed', deliveryResult: 'mock_failed', attempts, error: String(error?.message || 'delivery failed') };
        }
      }
      const queued = this.queue.find(item => item.id === notification.id);
      if (queued) { queued.status = result.status; queued.attempts = result.attempts || attempts; }
      deliveries.push(result);
    }
    return deliveries;
  }
}

module.exports = { NotificationDispatcher, MockNotificationProvider };

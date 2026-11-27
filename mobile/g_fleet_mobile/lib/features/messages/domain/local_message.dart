enum MessageSender { customer, staff }

enum LocalSendState { sending, saved, failed }

final class LocalMessage {
  const LocalMessage({
    required this.id,
    this.conversationId = 'rental-shop',
    required this.sender,
    required this.text,
    required this.createdAt,
    this.state = LocalSendState.saved,
    this.unread = false,
    this.seeded = false,
  });

  final String id;
  final String conversationId;
  final MessageSender sender;
  final String text;
  final DateTime createdAt;
  final LocalSendState state;
  final bool unread;
  final bool seeded;

  LocalMessage copyWith({LocalSendState? state, bool? unread}) => LocalMessage(
    id: id,
    conversationId: conversationId,
    sender: sender,
    text: text,
    createdAt: createdAt,
    state: state ?? this.state,
    unread: unread ?? this.unread,
    seeded: seeded,
  );
}

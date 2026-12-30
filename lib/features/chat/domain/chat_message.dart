/// Message types supported in a private 1-to-1 chat conversation.
enum ChatMessageType {
  text,
  broadcast,
  eventNew,
  eventUpdate,
  eventCancelled,
  absentReminder,
  birthdayWish,
  system;

  static ChatMessageType fromDb(String? value) {
    switch (value) {
      case 'broadcast':
        return ChatMessageType.broadcast;
      case 'event_new':
        return ChatMessageType.eventNew;
      case 'event_update':
        return ChatMessageType.eventUpdate;
      case 'event_cancelled':
        return ChatMessageType.eventCancelled;
      case 'absent_reminder':
        return ChatMessageType.absentReminder;
      case 'birthday_wish':
        return ChatMessageType.birthdayWish;
      case 'system':
        return ChatMessageType.system;
      default:
        return ChatMessageType.text;
    }
  }
}

/// Represents a single message inside a private [ChatConversation].
class ChatMessage {
  final String id;
  final String conversationId;
  final String? senderUserId;
  final String senderRole;
  final String? senderName;
  final String messageText;
  final ChatMessageType messageType;
  final String? broadcastBatchId;
  final String? eventId;
  final String? attachmentUrl;
  final String? attachmentType;
  final String? attachmentName;
  final bool deletedForEveryone;
  final bool hiddenForMember;
  final bool hiddenForAdmin;
  final String? idempotencyKey;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.conversationId,
    this.senderUserId,
    required this.senderRole,
    this.senderName,
    required this.messageText,
    this.messageType = ChatMessageType.text,
    this.broadcastBatchId,
    this.eventId,
    this.attachmentUrl,
    this.attachmentType,
    this.attachmentName,
    this.deletedForEveryone = false,
    this.hiddenForMember = false,
    this.hiddenForAdmin = false,
    this.idempotencyKey,
    this.deliveredAt,
    this.readAt,
    required this.createdAt,
  });

  bool get isFromMember => senderRole == 'member';
  bool get isFromAdmin =>
      senderRole == 'main_admin' || senderRole == 'co_admin';
  bool get isSystem => senderRole == 'system';
  bool get isRead => readAt != null;
  bool get isDelivered => deliveredAt != null || readAt != null;
  bool get hasAttachment =>
      !deletedForEveryone &&
      attachmentUrl != null &&
      attachmentUrl!.isNotEmpty;
  bool get isImageAttachment =>
      hasAttachment && attachmentType == 'image';
  bool get isPdfAttachment =>
      hasAttachment && attachmentType == 'pdf';
  bool get isAudioAttachment =>
      hasAttachment && attachmentType == 'audio';

  bool isHiddenFor({required bool isMember}) =>
      isMember ? hiddenForMember : hiddenForAdmin;

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      senderUserId: map['sender_user_id'] as String?,
      senderRole: (map['sender_role'] as String?) ?? 'system',
      senderName: map['sender_name'] as String?,
      messageText: (map['message_text'] as String?) ?? '',
      messageType: ChatMessageType.fromDb(map['message_type'] as String?),
      broadcastBatchId: map['broadcast_batch_id'] as String?,
      eventId: map['event_id'] as String?,
      attachmentUrl: map['attachment_url'] as String?,
      attachmentType: map['attachment_type'] as String?,
      attachmentName: map['attachment_name'] as String?,
      deletedForEveryone: (map['deleted_for_everyone'] as bool?) ?? false,
      hiddenForMember: (map['hidden_for_member'] as bool?) ?? false,
      hiddenForAdmin: (map['hidden_for_admin'] as bool?) ?? false,
      idempotencyKey: map['idempotency_key'] as String?,
      deliveredAt: map['delivered_at'] != null
          ? DateTime.tryParse(map['delivered_at'].toString())
          : null,
      readAt: map['read_at'] != null
          ? DateTime.tryParse(map['read_at'].toString())
          : null,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// Summary of an Admin broadcast batch.
class ChatBroadcast {
  final String id;
  final String senderUserId;
  final String senderRole;
  final String? title;
  final String messageText;
  final String targetMode;
  final int recipientCount;
  final DateTime createdAt;

  const ChatBroadcast({
    required this.id,
    required this.senderUserId,
    required this.senderRole,
    this.title,
    required this.messageText,
    required this.targetMode,
    required this.recipientCount,
    required this.createdAt,
  });

  factory ChatBroadcast.fromMap(Map<String, dynamic> map) {
    return ChatBroadcast(
      id: map['id'] as String,
      senderUserId: map['sender_user_id'] as String,
      senderRole: map['sender_role'] as String,
      title: map['title'] as String?,
      messageText: map['message_text'] as String,
      targetMode: map['target_mode'] as String,
      recipientCount: (map['recipient_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

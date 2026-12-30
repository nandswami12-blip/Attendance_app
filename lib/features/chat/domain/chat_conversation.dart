import '../../members/domain/member_model.dart';

/// Represents a strictly private 1-to-1 conversation between a single Member
/// and Mandal Admins (Main Admin / authorized Co-Admins).
class ChatConversation {
  final String id;
  final String memberId;
  final String channel; // 'main_admin' | 'co_admin'
  final int memberUnreadCount;
  final int adminUnreadCount;
  final DateTime? lastMessageAt;
  final String? lastMessagePreview;
  final String? lastSenderRole;
  final DateTime? lastMessageDeliveredAt;
  final DateTime? lastMessageReadAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Joined member metadata for Admin Inbox display (optional for Member view)
  final int? memberNumber;
  final String? memberName;
  final String? memberPhotoUrl;
  final String? memberChatPhotoUrl;
  final String? memberStatus;
  final String? memberVibhag;

  const ChatConversation({
    required this.id,
    required this.memberId,
    this.channel = 'main_admin',
    this.memberUnreadCount = 0,
    this.adminUnreadCount = 0,
    this.lastMessageAt,
    this.lastMessagePreview,
    this.lastSenderRole,
    this.lastMessageDeliveredAt,
    this.lastMessageReadAt,
    required this.createdAt,
    required this.updatedAt,
    this.memberNumber,
    this.memberName,
    this.memberPhotoUrl,
    this.memberChatPhotoUrl,
    this.memberStatus,
    this.memberVibhag,
  });

  bool get isCoAdminChannel =>
      channel == 'co_admin' || channel.startsWith('co_admin:');
  bool get isLastMessageRead => lastMessageReadAt != null;
  bool get isLastMessageDelivered =>
      lastMessageDeliveredAt != null || lastMessageReadAt != null;

  /// Shows member's custom chat face photo if set, otherwise automatically falls
  /// back to the member's ID profile photo.
  String? get displayPhotoUrl =>
      Member.normalizePhotoUrl(memberChatPhotoUrl) ??
      Member.normalizePhotoUrl(memberPhotoUrl);

  bool get hasCustomChatPhoto =>
      Member.normalizePhotoUrl(memberChatPhotoUrl) != null;

  factory ChatConversation.fromMap(Map<String, dynamic> map) {
    final memberMap = map['members'] is Map<String, dynamic>
        ? map['members'] as Map<String, dynamic>
        : null;

    return ChatConversation(
      id: map['id'] as String,
      memberId: map['member_id'] as String,
      channel: (map['channel'] as String?) ?? 'main_admin',
      memberUnreadCount: (map['member_unread_count'] as num?)?.toInt() ?? 0,
      adminUnreadCount: (map['admin_unread_count'] as num?)?.toInt() ?? 0,
      lastMessageAt: map['last_message_at'] != null
          ? DateTime.tryParse(map['last_message_at'].toString())
          : null,
      lastMessagePreview: map['last_message_preview'] as String?,
      lastSenderRole: map['last_sender_role'] as String?,
      lastMessageDeliveredAt: map['last_message_delivered_at'] != null
          ? DateTime.tryParse(map['last_message_delivered_at'].toString())
          : null,
      lastMessageReadAt: map['last_message_read_at'] != null
          ? DateTime.tryParse(map['last_message_read_at'].toString())
          : null,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now(),
      memberNumber: (memberMap?['member_number'] as num?)?.toInt(),
      memberName: memberMap?['full_name'] as String?,
      memberPhotoUrl: memberMap?['photo_url'] as String?,
      memberChatPhotoUrl: memberMap?['chat_photo_url'] as String?,
      memberStatus: memberMap?['status'] as String?,
      memberVibhag: memberMap?['vibhag'] as String?,
    );
  }
}

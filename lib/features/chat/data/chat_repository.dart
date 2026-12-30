import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../members/domain/member_model.dart';
import '../domain/chat_conversation.dart';
import '../domain/chat_message.dart';

class BroadcastDeliverySummary {
  final String broadcastId;
  final String? title;
  final String messageText;
  final String senderRole;
  final String targetMode;
  final DateTime createdAt;
  final int totalCount;
  final int deliveredCount;
  final int notDeliveredCount;
  final int readCount;

  const BroadcastDeliverySummary({
    required this.broadcastId,
    this.title,
    required this.messageText,
    required this.senderRole,
    required this.targetMode,
    required this.createdAt,
    required this.totalCount,
    required this.deliveredCount,
    required this.notDeliveredCount,
    required this.readCount,
  });

  factory BroadcastDeliverySummary.fromMap(Map<String, dynamic> map) {
    return BroadcastDeliverySummary(
      broadcastId: map['broadcast_id'] as String,
      title: map['title'] as String?,
      messageText: (map['message_text'] as String?) ?? '',
      senderRole: (map['sender_role'] as String?) ?? 'main_admin',
      targetMode: (map['target_mode'] as String?) ?? 'all_active',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
      totalCount: (map['total_count'] as num?)?.toInt() ?? 0,
      deliveredCount: (map['delivered_count'] as num?)?.toInt() ?? 0,
      notDeliveredCount: (map['not_delivered_count'] as num?)?.toInt() ?? 0,
      readCount: (map['read_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class EventDeliverySummary {
  final String eventId;
  final String eventName;
  final String eventDate;
  final String vibhag;
  final DateTime lastSentAt;
  final int totalCount;
  final int deliveredCount;
  final int notDeliveredCount;
  final int readCount;

  const EventDeliverySummary({
    required this.eventId,
    required this.eventName,
    required this.eventDate,
    required this.vibhag,
    required this.lastSentAt,
    required this.totalCount,
    required this.deliveredCount,
    required this.notDeliveredCount,
    required this.readCount,
  });

  factory EventDeliverySummary.fromMap(Map<String, dynamic> map) {
    return EventDeliverySummary(
      eventId: map['event_id'] as String,
      eventName: (map['event_name'] as String?) ?? '',
      eventDate: (map['event_date'] as String?) ?? '',
      vibhag: (map['vibhag'] as String?) ?? 'A',
      lastSentAt: DateTime.tryParse(map['last_sent_at']?.toString() ?? '') ??
          DateTime.now(),
      totalCount: (map['total_count'] as num?)?.toInt() ?? 0,
      deliveredCount: (map['delivered_count'] as num?)?.toInt() ?? 0,
      notDeliveredCount: (map['not_delivered_count'] as num?)?.toInt() ?? 0,
      readCount: (map['read_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class RecipientDeliveryStatus {
  final String memberId;
  final String conversationId;
  final int memberNumber;
  final String fullName;
  final String mobileNumber;
  final String vibhag;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final DateTime sentAt;

  const RecipientDeliveryStatus({
    required this.memberId,
    required this.conversationId,
    required this.memberNumber,
    required this.fullName,
    required this.mobileNumber,
    required this.vibhag,
    this.deliveredAt,
    this.readAt,
    required this.sentAt,
  });

  bool get isRead => readAt != null;
  bool get isDelivered => deliveredAt != null || readAt != null;

  factory RecipientDeliveryStatus.fromMap(Map<String, dynamic> map) {
    return RecipientDeliveryStatus(
      memberId: map['member_id'] as String,
      conversationId: map['conversation_id'] as String,
      memberNumber: (map['member_number'] as num?)?.toInt() ?? 0,
      fullName: (map['full_name'] as String?) ?? '',
      mobileNumber: (map['mobile_number'] as String?) ?? '',
      vibhag: (map['vibhag'] as String?) ?? 'A',
      deliveredAt: map['delivered_at'] != null
          ? DateTime.tryParse(map['delivered_at'].toString())
          : null,
      readAt: map['read_at'] != null
          ? DateTime.tryParse(map['read_at'].toString())
          : null,
      sentAt:
          DateTime.tryParse(map['sent_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

/// Result of enqueueing automatic event chat notifications and attempting
/// immediate server-side dispatch.
class EventChatEnqueueResult {
  final int enqueuedCount;
  final bool immediateDispatchSucceeded;
  final String? dispatchError;

  const EventChatEnqueueResult({
    required this.enqueuedCount,
    required this.immediateDispatchSucceeded,
    this.dispatchError,
  });
}

/// Repository for the Private In-App Chat System.
///
/// All authorization, anti-impersonation (`sender_user_id` / `sender_role`),
/// and broadcast fan-out rules are enforced server-side in Supabase RLS and
/// `SECURITY DEFINER` RPCs.
class ChatRepository {
  ChatRepository(this._client);

  final SupabaseClient _client;

  static String generateIdempotencyKey([String prefix = 'msg']) {
    final rng = Random.secure();
    final r1 = rng.nextInt(1 << 30).toRadixString(16).padLeft(8, '0');
    final r2 = rng.nextInt(1 << 30).toRadixString(16).padLeft(8, '0');
    return '$prefix:${DateTime.now().microsecondsSinceEpoch}:$r1$r2';
  }

  /// Ensures a private 1-to-1 conversation exists for [memberId] (or for the
  /// currently signed-in Member/Co-Admin when [memberId] is null) and returns its ID.
  Future<String> getOrCreateConversation({
    String? memberId,
    String channel = 'main_admin',
  }) async {
    final res = await SupabaseConfig.runWithAuthRetry(
      () => _client.rpc(
        'get_or_create_member_conversation',
        params: {
          'p_member_id': memberId,
          'p_channel': channel,
        },
      ),
    );
    return res as String;
  }

  /// Fetches all conversations for the Admin / authorized Co-Admin Inbox,
  /// joined with member number, name, photo, and status.
  Future<List<ChatConversation>> fetchInboxConversations() async {
    final rows = await _client
        .from('chat_conversations')
        .select(
          '*, members(member_number, full_name, photo_url, chat_photo_url, status, vibhag)',
        )
        .order('last_message_at', ascending: false, nullsFirst: false)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(ChatConversation.fromMap)
        .toList();
  }

  /// Realtime stream of Admin Inbox conversations.
  /// Re-queries joined member metadata whenever `chat_conversations` changes.
  Stream<List<ChatConversation>> watchInboxConversations() {
    return resilientRealtimeStream(
      () => _client
          .from('chat_conversations')
          .stream(primaryKey: ['id'])
          .order('last_message_at', ascending: false)
          .asyncMap((_) => fetchInboxConversations()),
      restFallback: fetchInboxConversations,
    );
  }

  Future<List<Map<String, String>>> fetchVibhagCoAdmins() async {
    try {
      final rows = await _client.rpc('get_vibhag_coadmins');
      return (rows as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()
          .map((r) => {
                'id': r['id']?.toString() ?? '',
                'name': r['name']?.toString() ?? 'Co-Admin',
                'mobile_number': r['mobile_number']?.toString() ?? '',
                'vibhag': r['vibhag']?.toString() ?? 'A',
              })
          .where((m) => m['id']!.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Realtime stream of the currently signed-in Member's (or Co-Admin's) conversation
  /// on [channel] ('main_admin' | 'co_admin').
  Stream<ChatConversation?> watchMemberConversation(
    String memberId, {
    String channel = 'main_admin',
  }) {
    return resilientRealtimeStream(
      () => _client
          .from('chat_conversations')
          .stream(primaryKey: ['id'])
          .eq('member_id', memberId)
          .map((rows) {
            for (final r in rows) {
              final conv = ChatConversation.fromMap(r);
              if (channel == 'co_admin'
                  ? conv.isCoAdminChannel
                  : conv.channel == channel) {
                return conv;
              }
            }
            return null;
          }),
    );
  }

  /// Realtime stream of ALL Co-Admin channel conversations for a Member.
  Stream<List<ChatConversation>> watchMemberCoAdminConversations(
    String memberId,
  ) {
    return resilientRealtimeStream(
      () => _client
          .from('chat_conversations')
          .stream(primaryKey: ['id'])
          .eq('member_id', memberId)
          .map((rows) => rows
              .map(ChatConversation.fromMap)
              .where((c) => c.isCoAdminChannel)
              .toList()),
    );
  }

  /// Realtime stream of messages inside a private [conversationId].
  /// Deduplicates by message ID and preserves chronological order.
  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    return resilientRealtimeStream(
      () => _client
          .from('chat_messages')
          .stream(primaryKey: ['id'])
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true)
          .map((rows) {
            final seen = <String>{};
            final list = <ChatMessage>[];
            for (final row in rows) {
              final msg = ChatMessage.fromMap(row);
              if (seen.add(msg.id)) {
                list.add(msg);
              }
            }
            return list;
          }),
    );
  }

  void _dispatchPushBestEffort(Map<String, dynamic> body) {
    unawaited(
      _client.functions
          .invoke('send-push-notification', body: body)
          .then<void>((res) {
        if (res.status >= 400) {
          debugPrint(
            '[ChatRepository] send-push-notification HTTP ${res.status}: ${res.data}',
          );
        }
      }).catchError((Object e) {
        debugPrint('[ChatRepository] send-push-notification skipped: $e');
      }),
    );
  }

  /// Uploads a chat image or PDF to Storage and returns its public URL.
  Future<String> uploadChatAttachment({
    required Uint8List bytes,
    required String folder,
    required String fileName,
    required String type,
  }) async {
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ts = DateTime.now().microsecondsSinceEpoch;
    final path = 'chat_attachments/$folder/${ts}_$safeName';
    await _client.storage.from('member-photos').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: type == 'pdf'
                ? 'application/pdf'
                : (type == 'audio' ? 'audio/mp4' : 'image/jpeg'),
          ),
        );
    return _client.storage.from('member-photos').getPublicUrl(path);
  }

  /// Uploads and saves a custom chat face photo for a member (can be called by
  /// the Member themselves for their own chat, or by Admin / Co-Admin).
  /// When [alsoUpdateIdPhoto] is true (or member's ID photo is empty), `photo_url`
  /// is also updated automatically in SQL.
  Future<String> uploadAndSaveMemberChatPhoto({
    required Uint8List bytes,
    String? memberId,
    bool alsoUpdateIdPhoto = false,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw Exception('Not signed in');
    final ts = DateTime.now().microsecondsSinceEpoch;
    final path = 'chat_profiles/$uid/member_face_$ts.jpg';
    await _client.storage.from('member-photos').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _client.storage.from('member-photos').getPublicUrl(path);
    await _client.rpc(
      'update_member_chat_photo',
      params: {
        'p_photo_url': url,
        'p_member_id': memberId,
        'p_update_id_photo': alsoUpdateIdPhoto,
      },
    );
    return url;
  }

  /// Clears custom chat photo so the member's ID photo is used automatically.
  Future<void> clearMemberChatPhoto({String? memberId}) async {
    await _client.rpc(
      'update_member_chat_photo',
      params: {
        'p_photo_url': '',
        'p_member_id': memberId,
        'p_update_id_photo': false,
      },
    );
  }

  /// Uploads and saves Admin / Mandal's own chat avatar shown to members.
  Future<String> uploadAndSaveAdminChatPhoto({
    required Uint8List bytes,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw Exception('Not signed in');
    final ts = DateTime.now().microsecondsSinceEpoch;
    final path = 'chat_profiles/$uid/admin_face_$ts.jpg';
    await _client.storage.from('member-photos').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _client.storage.from('member-photos').getPublicUrl(path);
    await _client.rpc(
      'set_admin_chat_photo',
      params: {'p_photo_url': url},
    );
    return url;
  }

  Future<void> clearAdminChatPhoto() async {
    await _client.rpc(
      'set_admin_chat_photo',
      params: {'p_photo_url': ''},
    );
  }

  Stream<String?> watchAdminChatPhoto() {
    if (!SupabaseConfig.isConfigured) return Stream.value(null);
    return resilientRealtimeStream(
      () => _client
          .from('app_config')
          .stream(primaryKey: ['key'])
          .eq('key', 'admin_chat_avatar')
          .map((rows) {
        if (rows.isEmpty) return null;
        final val = rows.first['value'];
        if (val is Map) {
          return Member.normalizePhotoUrl(val['photo_url']?.toString());
        }
        return null;
      }),
    );
  }

  /// Silently marks the signed-in member's app as installed & active in DB.
  Future<void> markMemberAppInstalled({String platform = 'android'}) async {
    if (!SupabaseConfig.isConfigured || _client.auth.currentUser == null) {
      return;
    }
    try {
      await _client.rpc(
        'mark_member_app_installed',
        params: {'p_platform': platform},
      );
    } catch (_) {}
  }

  /// Broadcasts an in-app + FCM Push notification when Gallery photos or
  /// Satsang videos are uploaded by an Admin / Co-Admin.
  Future<void> announceMediaUpload({
    required String mediaKind,
    required String title,
    String? eventId,
    String? imageUrl,
  }) async {
    try {
      await _client.rpc(
        'announce_media_upload',
        params: {
          'p_media_kind': mediaKind,
          'p_title': title,
          'p_event_id': eventId,
        },
      );
    } catch (e) {
      debugPrint('[ChatRepository] announce_media_upload skipped: $e');
    }
    _dispatchPushBestEffort({
      'kind': 'media_upload',
      'media_kind': mediaKind,
      'title': title,
      if (eventId != null) 'event_id': eventId,
      if (imageUrl != null) 'image_url': imageUrl,
    });
  }

  /// Sends a private text/media message via `send_private_chat_message` RPC.
  /// The server always derives `sender_user_id` and `sender_role` from auth.
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String messageText,
    String? idempotencyKey,
    String? attachmentUrl,
    String? attachmentType,
    String? attachmentName,
  }) async {
    final res = await SupabaseConfig.runWithAuthRetry(
      () => _client.rpc(
        'send_private_chat_message',
        params: {
          'p_conversation_id': conversationId,
          'p_message_text': messageText.trim(),
          'p_idempotency_key': idempotencyKey ?? generateIdempotencyKey('msg'),
          'p_attachment_url': attachmentUrl,
          'p_attachment_type': attachmentType,
          'p_attachment_name': attachmentName,
        },
      ),
    );
    final msg = ChatMessage.fromMap(Map<String, dynamic>.from(res as Map));
    _dispatchPushBestEffort({
      'kind': 'chat_message',
      'message_id': msg.id,
    });
    return msg;
  }

  /// Marks all unread messages from the opposite side in [conversationId]
  /// as read and resets the caller's unread counter.
  Future<void> markConversationRead(String conversationId) async {
    await SupabaseConfig.runWithAuthRetry(
      () => _client.rpc(
        'mark_conversation_read',
        params: {'p_conversation_id': conversationId},
      ),
    );
  }

  /// Marks pending messages addressed to the current user as delivered.
  Future<void> markMessagesDelivered({String? conversationId}) async {
    try {
      await _client.rpc(
        'mark_messages_delivered',
        params: {'p_conversation_id': conversationId},
      );
    } catch (_) {
      // Best-effort delivery acknowledgement
    }
  }

  Future<List<BroadcastDeliverySummary>> fetchBroadcastDeliveryReport() async {
    final rows = await _client.rpc('get_broadcast_delivery_report');
    return (rows as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(BroadcastDeliverySummary.fromMap)
        .toList();
  }

  Future<List<RecipientDeliveryStatus>> fetchBroadcastRecipientsStatus(
    String broadcastId,
  ) async {
    final rows = await _client.rpc(
      'get_broadcast_recipients_status',
      params: {'p_broadcast_id': broadcastId},
    );
    return (rows as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(RecipientDeliveryStatus.fromMap)
        .toList();
  }

  Future<List<EventDeliverySummary>> fetchEventChatDeliveryReport() async {
    final rows = await _client.rpc('get_event_chat_delivery_report');
    return (rows as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(EventDeliverySummary.fromMap)
        .toList();
  }

  Future<List<RecipientDeliveryStatus>> fetchEventChatRecipientsStatus(
    String eventId,
  ) async {
    final rows = await _client.rpc(
      'get_event_chat_recipients_status',
      params: {'p_event_id': eventId},
    );
    return (rows as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(RecipientDeliveryStatus.fromMap)
        .toList();
  }

  /// Deletes a single chat message in two WhatsApp-style modes:
  /// - `'me'`: hides only for the current user's side
  /// - `'everyone'`: deletes text & media for both sides
  Future<void> deleteMessage({
    required String messageId,
    required String mode,
  }) async {
    await _client.rpc(
      'delete_chat_message',
      params: {
        'p_message_id': messageId,
        'p_mode': mode,
      },
    );
  }

  /// Clears/deletes an entire conversation thread (`'me'` or `'everyone'`).
  Future<void> clearConversation({
    required String conversationId,
    String mode = 'me',
  }) async {
    await _client.rpc(
      'clear_chat_conversation',
      params: {
        'p_conversation_id': conversationId,
        'p_mode': mode,
      },
    );
  }

  /// Sends a private 1-to-1 broadcast to all active Members (when
  /// [memberIds] is null/empty) or to specific selected Members.
  Future<ChatBroadcast> sendBroadcast({
    required String messageText,
    List<String>? memberIds,
    String? title,
    String? idempotencyKey,
    String? attachmentUrl,
    String? attachmentType,
    String? attachmentName,
  }) async {
    final res = await _client.rpc(
      'send_chat_broadcast',
      params: {
        'p_message_text': messageText.trim(),
        'p_member_ids':
            (memberIds == null || memberIds.isEmpty) ? null : memberIds,
        'p_title': title,
        'p_idempotency_key': idempotencyKey ?? generateIdempotencyKey('bc'),
        'p_attachment_url': attachmentUrl,
        'p_attachment_type': attachmentType,
        'p_attachment_name': attachmentName,
      },
    );
    final broadcast = ChatBroadcast.fromMap(Map<String, dynamic>.from(res as Map));
    _dispatchPushBestEffort({
      'kind': 'broadcast',
      'broadcast_id': broadcast.id,
    });
    return broadcast;
  }

  /// Attempts immediate server-side dispatch of any due `scheduled_chat_jobs`
  /// via the `process-scheduled-chats` Edge Function (Main Admin only).
  /// Co-Admin / offline failures are logged and captured in [dispatchError]
  /// while the 10-minute server cron handles delivery reliably.
  Future<EventChatEnqueueResult> triggerScheduledChatDispatch({
    int enqueuedCount = 0,
  }) async {
    try {
      final response = await _client.functions.invoke('process-scheduled-chats');
      if (response.status >= 400) {
        final err =
            'Edge Function returned status ${response.status}: ${response.data}';
        debugPrint('[ChatRepository] process-scheduled-chats failed: $err');
        return EventChatEnqueueResult(
          enqueuedCount: enqueuedCount,
          immediateDispatchSucceeded: false,
          dispatchError: err,
        );
      }
      return EventChatEnqueueResult(
        enqueuedCount: enqueuedCount,
        immediateDispatchSucceeded: true,
      );
    } catch (e, st) {
      final err = e.toString();
      debugPrint(
          '[ChatRepository] process-scheduled-chats invocation error: $err\n$st');
      return EventChatEnqueueResult(
        enqueuedCount: enqueuedCount,
        immediateDispatchSucceeded: false,
        dispatchError: err,
      );
    }
  }

  /// Enqueues automatic private chat notifications for a newly created or
  /// updated event and attempts immediate delivery via Edge Function.
  /// Note: `create_event_record` and `update_event_record` also enqueue these
  /// jobs atomically inside PostgreSQL.
  Future<EventChatEnqueueResult> enqueueEventChatNotifications({
    required String eventId,
    required bool isUpdate,
    String? versionTag,
  }) async {
    final count = await _client.rpc(
      'enqueue_event_chat_notifications',
      params: {
        'p_event_id': eventId,
        'p_job_type': isUpdate ? 'event_update' : 'event_new',
        'p_version_tag': versionTag,
      },
    );
    final enqueuedCount = (count as num?)?.toInt() ?? 0;
    return triggerScheduledChatDispatch(enqueuedCount: enqueuedCount);
  }

  /// Enqueues next-day automatic private chat reminders for Members marked
  /// Absent for [eventId]. Delivery is scheduled for 09:00 AM IST on the
  /// next calendar day via the server-side scheduled job processor.
  Future<int> enqueueAbsentChatReminders({required String eventId}) async {
    final count = await _client.rpc(
      'enqueue_absent_chat_reminders',
      params: {'p_event_id': eventId},
    );
    return (count as num?)?.toInt() ?? 0;
  }
}

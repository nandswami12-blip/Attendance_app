import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/models/app_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/chat_conversation.dart';
import '../domain/chat_message.dart';
import 'chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(Supabase.instance.client);
});

/// Admin / authorized Co-Admin Inbox stream.
/// Returns an empty stream if Supabase is not configured or caller lacks access.
final chatInboxConversationsProvider =
    StreamProvider.autoDispose<List<ChatConversation>>((ref) {
  if (!SupabaseConfig.isConfigured) {
    return Stream.value(const <ChatConversation>[]);
  }
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null) {
    return Stream.value(const <ChatConversation>[]);
  }
  final canView = user.role == UserRole.mainAdmin ||
      (user.role == UserRole.coAdmin &&
          ((user.permissions?.canViewMemberChats ?? false) ||
              (user.permissions?.canReplyToMemberChats ?? false)));
  if (!canView) {
    return Stream.value(const <ChatConversation>[]);
  }
  return ref.watch(chatRepositoryProvider).watchInboxConversations();
});

/// Currently signed-in Member's (or Co-Admin's direct Admin-chat) Main Admin conversation stream.
final myChatConversationProvider =
    StreamProvider.autoDispose<ChatConversation?>((ref) {
  if (!SupabaseConfig.isConfigured) {
    return Stream.value(null);
  }
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  final memberId = user?.memberId;
  if (user == null ||
      (user.role != UserRole.member && user.role != UserRole.coAdmin) ||
      memberId == null) {
    return Stream.value(null);
  }
  return ref
      .watch(chatRepositoryProvider)
      .watchMemberConversation(memberId, channel: 'main_admin');
});

/// Currently signed-in Member's separate Co-Admin conversations stream.
final myCoAdminChatConversationsProvider =
    StreamProvider.autoDispose<List<ChatConversation>>((ref) {
  if (!SupabaseConfig.isConfigured) {
    return Stream.value(const <ChatConversation>[]);
  }
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  final memberId = user?.memberId;
  if (user == null || user.role != UserRole.member || memberId == null) {
    return Stream.value(const <ChatConversation>[]);
  }
  return ref
      .watch(chatRepositoryProvider)
      .watchMemberCoAdminConversations(memberId);
});

/// Active Co-Admins in the signed-in user's Vibhag.
final vibhagCoAdminsProvider =
    FutureProvider.autoDispose<List<Map<String, String>>>((ref) async {
  if (!SupabaseConfig.isConfigured) return const [];
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null) return const [];
  return ref.watch(chatRepositoryProvider).fetchVibhagCoAdmins();
});

/// Unread count for Member -> Main Admin chat.
final myMainAdminUnreadCountProvider = Provider.autoDispose<int>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null || user.role != UserRole.member) return 0;
  final conv = ref.watch(myChatConversationProvider).valueOrNull;
  return conv?.memberUnreadCount ?? 0;
});

/// Unread count for Member -> Co-Admin chat (across all Co-Admins).
final myCoAdminUnreadCountProvider = Provider.autoDispose<int>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null || user.role != UserRole.member) return 0;
  final list =
      ref.watch(myCoAdminChatConversationsProvider).valueOrNull ?? const [];
  var total = 0;
  for (final c in list) {
    total += c.memberUnreadCount;
  }
  return total;
});

/// Unread count for a Co-Admin's direct chat with Main Admin.
final myAdminChatUnreadCountProvider = Provider.autoDispose<int>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null || user.role != UserRole.coAdmin) return 0;
  final conv = ref.watch(myChatConversationProvider).valueOrNull;
  return conv?.memberUnreadCount ?? 0;
});

/// Realtime messages stream for a specific [conversationId].
final chatMessagesProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, String>((ref, conversationId) {
  if (!SupabaseConfig.isConfigured || conversationId.isEmpty) {
    return Stream.value(const <ChatMessage>[]);
  }
  return ref.watch(chatRepositoryProvider).watchMessages(conversationId);
});

/// Shared Admin / Mandal Chat Avatar URL configured by Admins for chat headers.
final adminChatPhotoProvider = StreamProvider.autoDispose<String?>((ref) {
  if (!SupabaseConfig.isConfigured) {
    return Stream.value(null);
  }
  return ref.watch(chatRepositoryProvider).watchAdminChatPhoto();
});

/// Total unread chat badge count for the current user (Member or Admin).
final totalUnreadChatCountProvider = Provider.autoDispose<int>((ref) {
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null) return 0;

  if (user.role == UserRole.member) {
    final mainUnread = ref.watch(myMainAdminUnreadCountProvider);
    final coUnread = ref.watch(myCoAdminUnreadCountProvider);
    return mainUnread + coUnread;
  }

  final canView = user.role == UserRole.mainAdmin ||
      (user.role == UserRole.coAdmin &&
          ((user.permissions?.canViewMemberChats ?? false) ||
              (user.permissions?.canReplyToMemberChats ?? false)));
  if (!canView) return 0;

  final list = ref.watch(chatInboxConversationsProvider).valueOrNull ?? const [];
  var total = 0;
  for (final c in list) {
    if (user.role == UserRole.coAdmin && c.memberId == user.memberId) {
      continue;
    }
    total += c.adminUnreadCount;
  }
  return total;
});

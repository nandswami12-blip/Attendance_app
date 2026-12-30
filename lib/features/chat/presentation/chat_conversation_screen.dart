import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../../notifications/data/notification_service.dart';
import '../data/chat_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat_message.dart';
import 'widgets/chat_empty_state.dart';
import 'widgets/chat_message_bubble.dart';
import 'widgets/chat_message_input.dart';

class ChatConversationScreen extends ConsumerStatefulWidget {
  final String? conversationId;
  final String? memberId;
  final String? title;
  final String? subtitle;
  final String channel;

  const ChatConversationScreen({
    super.key,
    this.conversationId,
    this.memberId,
    this.title,
    this.subtitle,
    this.channel = 'main_admin',
  });

  @override
  ConsumerState<ChatConversationScreen> createState() =>
      _ChatConversationScreenState();
}

class _ChatConversationScreenState
    extends ConsumerState<ChatConversationScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  String? _resolvedConversationId;
  late String _activeChannel =
      (widget.channel == 'co_admin' || widget.channel.startsWith('co_admin:'))
          ? widget.channel
          : 'main_admin';
  String? _selectedCoAdminName;
  bool _resolvingConversation = false;
  Object? _resolveError;

  bool _isSending = false;
  String? _pendingIdempotencyKey;
  Uint8List? _pendingAttachmentBytes;
  String? _pendingAttachmentType;
  String? _pendingAttachmentName;
  int _lastMessageCount = 0;
  String? _lastMarkedReadLastMsgId;
  bool _initialScrolled = false;

  @override
  void initState() {
    super.initState();
    _resolvedConversationId = widget.conversationId;
    if (_resolvedConversationId != null && _resolvedConversationId!.isNotEmpty) {
      LocalNotificationHelper.activeConversationId = _resolvedConversationId;
    } else {
      _resolveMemberConversation();
    }
  }

  @override
  void dispose() {
    if (_resolvedConversationId != null &&
        LocalNotificationHelper.activeConversationId == _resolvedConversationId) {
      LocalNotificationHelper.activeConversationId = null;
    }
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolveMemberConversation() async {
    setState(() {
      _resolvingConversation = true;
      _resolveError = null;
    });
    try {
      final id = await ref
          .read(chatRepositoryProvider)
          .getOrCreateConversation(channel: _activeChannel);
      if (!mounted) return;
      LocalNotificationHelper.activeConversationId = id;
      setState(() {
        _resolvedConversationId = id;
        _resolvingConversation = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resolveError = e;
        _resolvingConversation = false;
      });
    }
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final max = _scrollCtrl.position.maxScrollExtent;
      if (animated) {
        _scrollCtrl.animateTo(
          max,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _scrollCtrl.jumpTo(max);
      }
    });
  }

  bool _isSelfCoAdminChat(AppUser? user) {
    if (user == null || user.role != UserRole.coAdmin) return false;
    return widget.conversationId == null ||
        (widget.memberId != null && widget.memberId == user.memberId);
  }

  void _maybeMarkRead(
    String conversationId,
    List<ChatMessage> messages,
    AppUser? user,
  ) {
    if (messages.isEmpty || user == null) return;
    final last = messages.last;
    final isSelfCoAdmin = _isSelfCoAdminChat(user);
    final hasUnreadFromOther = messages.any((m) {
      if (m.isRead) return false;
      if (user.role == UserRole.member) return !m.isFromMember;
      if (isSelfCoAdmin) {
        return m.senderRole == 'main_admin' || m.senderRole == 'system';
      }
      return m.isFromMember ||
          (user.role == UserRole.mainAdmin &&
              m.senderRole == 'co_admin' &&
              m.senderUserId != user.uid);
    });
    if (!hasUnreadFromOther) return;
    if (_lastMarkedReadLastMsgId == last.id) return;
    _lastMarkedReadLastMsgId = last.id;

    ref
        .read(chatRepositoryProvider)
        .markConversationRead(conversationId)
        .catchError((_) {});
  }

  Future<void> _pickImage() async {
    final xFile = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (xFile == null || !mounted) return;
    final bytes = await xFile.readAsBytes();
    if (!mounted) return;
    setState(() {
      _pendingAttachmentBytes = bytes;
      _pendingAttachmentType = 'image';
      _pendingAttachmentName = xFile.name;
    });
  }

  Future<void> _pickPdf() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: true,
    );
    if (res == null || res.files.isEmpty || !mounted) return;
    final file = res.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;
    setState(() {
      _pendingAttachmentBytes = bytes;
      _pendingAttachmentType = 'pdf';
      _pendingAttachmentName = file.name;
    });
  }

  Future<void> _handleSend(AppLocalizations l10n) async {
    final cid = _resolvedConversationId;
    final text = _msgCtrl.text.trim();
    final hasAttachment = _pendingAttachmentBytes != null;
    if (_isSending ||
        cid == null ||
        cid.isEmpty ||
        (text.isEmpty && !hasAttachment)) {
      return;
    }

    _pendingIdempotencyKey ??= ChatRepository.generateIdempotencyKey('msg');
    setState(() => _isSending = true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      String? attachmentUrl;
      final attachmentType = _pendingAttachmentType;
      final attachmentName = _pendingAttachmentName;

      if (hasAttachment && attachmentType != null) {
        attachmentUrl = await repo.uploadChatAttachment(
          bytes: _pendingAttachmentBytes!,
          folder: cid,
          fileName: attachmentName ??
              (attachmentType == 'pdf' ? 'document.pdf' : 'photo.jpg'),
          type: attachmentType,
        );
      }

      await repo.sendMessage(
        conversationId: cid,
        messageText: text,
        idempotencyKey: _pendingIdempotencyKey,
        attachmentUrl: attachmentUrl,
        attachmentType: attachmentType,
        attachmentName: attachmentName,
      );
      _msgCtrl.clear();
      _pendingIdempotencyKey = null;
      _pendingAttachmentBytes = null;
      _pendingAttachmentType = null;
      _pendingAttachmentName = null;
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${l10n.chatSendFailed}: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  bool _isMineMessage(ChatMessage msg, AppUser? user) {
    if (user == null) return false;
    if (user.role == UserRole.member) return msg.isFromMember;
    if (_isSelfCoAdminChat(user)) {
      return msg.senderRole == 'co_admin' || msg.senderUserId == user.uid;
    }
    return msg.isFromAdmin;
  }

  bool _canDeleteForEveryone(ChatMessage msg, AppUser? user) {
    if (user == null || msg.deletedForEveryone) return false;
    if (user.role == UserRole.mainAdmin) return true;
    if (user.role == UserRole.member) return msg.isFromMember;
    if (user.role == UserRole.coAdmin) {
      return msg.senderUserId == user.uid;
    }
    return false;
  }

  Future<void> _performDeleteMessage(
    AppLocalizations l10n,
    ChatMessage msg,
    String mode,
  ) async {
    final isGu = l10n.localeName == 'gu';
    try {
      await ref.read(chatRepositoryProvider).deleteMessage(
            messageId: msg.id,
            mode: mode,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            mode == 'everyone'
                ? (isGu
                    ? 'બધા માટે મેસેજ ડિલીટ થયો'
                    : 'Message deleted for everyone')
                : (isGu
                    ? 'મારા માટે મેસેજ ડિલીટ થયો'
                    : 'Message deleted for you'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '—';
    final l = dt.toLocal();
    final dd = l.day.toString().padLeft(2, '0');
    final mm = l.month.toString().padLeft(2, '0');
    final h12 = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final min = l.minute.toString().padLeft(2, '0');
    final period = l.hour >= 12 ? 'PM' : 'AM';
    return '$dd/$mm/${l.year} • $h12:$min $period';
  }

  Future<void> _showMessageInfoSheet(
    AppLocalizations l10n,
    ChatMessage msg,
    bool isMine,
  ) async {
    final isGu = l10n.localeName == 'gu';
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isGu ? 'મેસેજ માહિતી (Message Info)' : 'Message Info',
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryMaroon,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.done, color: AppColors.textSecondary),
                title: Text(isGu ? 'મોકલાયો (Sent)' : 'Sent'),
                subtitle: Text(_formatDateTime(msg.createdAt)),
              ),
              if (isMine) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.done_all,
                    color: msg.isDelivered
                        ? AppColors.primaryMaroon
                        : AppColors.textSecondary,
                  ),
                  title: Text(isGu ? 'પહોંચ્યો (Delivered)' : 'Delivered'),
                  subtitle: Text(
                    msg.isDelivered
                        ? _formatDateTime(msg.deliveredAt ?? msg.readAt)
                        : (isGu
                            ? 'હજુ પહોંચ્યો નથી (સામેનો ફોન ઓફલાઇન / એપ બાકી)'
                            : 'Not delivered yet'),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.done_all,
                    color: msg.isRead
                        ? const Color(0xFF0284C7)
                        : AppColors.textSecondary,
                  ),
                  title: Text(isGu ? 'જોયો / વાંચ્યો (Seen / Read)' : 'Seen / Read'),
                  subtitle: Text(
                    msg.isRead
                        ? _formatDateTime(msg.readAt)
                        : (isGu ? 'હજુ જોયો નથી' : 'Not seen yet'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMessageOptions(
    AppLocalizations l10n,
    ChatMessage msg,
    AppUser? user,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final canEveryone = _canDeleteForEveryone(msg, user);
    final isMine = _isMineMessage(msg, user);

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            if (isMine)
              ListTile(
                leading: Icon(
                  Icons.info_outline_rounded,
                  color: msg.isRead
                      ? const Color(0xFF0284C7)
                      : AppColors.primaryMaroon,
                ),
                title: Text(
                  isGu
                      ? 'મેસેજ માહિતી (પહોંચ્યો / જોયો)'
                      : 'Message Info (Delivered / Seen)',
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showMessageInfoSheet(l10n, msg, true);
                },
              ),
            if (!msg.deletedForEveryone && msg.messageText.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded,
                    color: AppColors.primaryMaroon),
                title: Text(isGu ? 'મેસેજ કોપી કરો' : 'Copy Text'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: msg.messageText));
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(isGu ? 'કોપી થઈ ગયું' : 'Copied to clipboard'),
                    ),
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.warningOrange),
              title: Text(
                isGu ? 'મારા માટે ડિલીટ કરો' : 'Delete for me',
              ),
              subtitle: Text(
                isGu
                    ? 'ફક્ત તમારા ફોનમાંથી જ દૂર થશે'
                    : 'Removes this message only from your chat',
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _performDeleteMessage(l10n, msg, 'me');
              },
            ),
            if (canEveryone)
              ListTile(
                leading: const Icon(Icons.delete_forever_rounded,
                    color: AppColors.errorRed),
                title: Text(
                  isGu ? 'બધા માટે ડિલીટ કરો' : 'Delete for everyone',
                  style: const TextStyle(
                    color: AppColors.errorRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  isGu
                      ? 'બંને બાજુથી મેસેજ કાયમ માટે દૂર થશે'
                      : 'Deletes this message for both sides',
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _performDeleteMessage(l10n, msg, 'everyone');
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClearChat(
    AppLocalizations l10n,
    String conversationId,
    String mode,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final isEveryone = mode == 'everyone';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isEveryone
              ? (isGu ? 'બધા માટે ચેટ ડિલીટ કરો?' : 'Delete Chat for Everyone?')
              : (isGu ? 'મારા માટે ચેટ સાફ કરો?' : 'Clear Chat for Me?'),
        ),
        content: Text(
          isEveryone
              ? (isGu
                  ? 'આ ચેટના બધા મેસેજ અને ફોટા બંને બાજુથી કાયમ માટે ડિલીટ થઈ જશે.'
                  : 'All messages and media in this conversation will be permanently deleted for everyone.')
              : (isGu
                  ? 'તમારી સ્ક્રીન પરથી બધા મેસેજ સાફ થઈ જશે (સામેવાળાને દેખાશે).'
                  : 'Messages will be cleared only from your device.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isEveryone ? AppColors.errorRed : AppColors.primaryMaroon,
              minimumSize: const Size(110, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(chatRepositoryProvider).clearConversation(
            conversationId: conversationId,
            mode: mode,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEveryone
                ? (isGu
                    ? 'બધા માટે ચેટ ડિલીટ થઈ'
                    : 'Chat deleted for everyone')
                : (isGu ? 'ચેટ સાફ થઈ ગઈ' : 'Chat cleared for you'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _uploadChatFacePhoto({
    required ImageSource source,
    required bool forAdmin,
    required bool isGu,
    String? targetMemberId,
    bool alsoUpdateIdPhoto = false,
  }) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 720,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final repo = ref.read(chatRepositoryProvider);
      if (forAdmin) {
        await repo.uploadAndSaveAdminChatPhoto(bytes: bytes);
        ref.invalidate(adminChatPhotoProvider);
      } else {
        await repo.uploadAndSaveMemberChatPhoto(
          bytes: bytes,
          memberId: targetMemberId,
          alsoUpdateIdPhoto: alsoUpdateIdPhoto,
        );
        ref.invalidate(membersStreamProvider);
        ref.invalidate(chatInboxConversationsProvider);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            forAdmin
                ? (isGu
                    ? 'એડમિન ચેટ ફોટો અપડેટ થયો ✓'
                    : 'Admin chat photo updated ✓')
                : (isGu
                    ? 'ચેટ ફેસ ફોટો અપડેટ થયો ✓'
                    : 'Chat face photo updated ✓'),
          ),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _openChatPhotoSheet({
    required AppLocalizations l10n,
    required AppUser? user,
    required Member? targetMember,
    required String? targetMemberId,
    required String? adminPhoto,
  }) async {
    final isGu = l10n.localeName == 'gu';
    final isMember = user?.role == UserRole.member;
    final hasCustomMemberChatPhoto = targetMember?.hasCustomChatPhoto ?? false;

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              if (isMember || targetMemberId != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isMember
                          ? (isGu
                              ? 'તમારો ચેટ ફેસ ફોટો'
                              : 'Your Chat Face Photo')
                          : (isGu
                              ? 'સભ્યનો ચેટ ફેસ ફોટો'
                              : 'Member Chat Face Photo'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined,
                      color: AppColors.primaryMaroon),
                  title: Text(isGu
                      ? 'ગેલેરીમાંથી ફોટો પસંદ કરો'
                      : 'Choose Photo from Gallery'),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await _uploadChatFacePhoto(
                      source: ImageSource.gallery,
                      forAdmin: false,
                      isGu: isGu,
                      targetMemberId: isMember ? null : targetMemberId,
                      alsoUpdateIdPhoto:
                          targetMember?.displayPhotoUrl == null,
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined,
                      color: AppColors.primaryMaroon),
                  title: Text(isGu
                      ? 'કેમેરાથી ફોટો લો'
                      : 'Take Photo with Camera'),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await _uploadChatFacePhoto(
                      source: ImageSource.camera,
                      forAdmin: false,
                      isGu: isGu,
                      targetMemberId: isMember ? null : targetMemberId,
                      alsoUpdateIdPhoto:
                          targetMember?.displayPhotoUrl == null,
                    );
                  },
                ),
                if (hasCustomMemberChatPhoto)
                  ListTile(
                    leading: const Icon(Icons.badge_outlined,
                        color: AppColors.accentGold),
                    title: Text(isGu
                        ? 'ID નો ફોટો ઓટોમેટિક રાખો'
                        : 'Use Member ID Photo Automatically'),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      try {
                        await ref.read(chatRepositoryProvider).clearMemberChatPhoto(
                              memberId: isMember ? null : targetMemberId,
                            );
                        ref.invalidate(membersStreamProvider);
                        ref.invalidate(chatInboxConversationsProvider);
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('$e'),
                              backgroundColor: AppColors.errorRed,
                            ),
                          );
                        }
                      }
                    },
                  ),
              ],
              if (!isMember) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isGu
                          ? 'એડમિન / મંડળનો પોતાનો ચેટ ફોટો'
                          : 'Admin / Mandal Chat Photo',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined,
                      color: AppColors.primaryMaroon),
                  title: Text(isGu
                      ? 'એડમિન ચેટ ફોટો (ગેલેરી)'
                      : 'Set Admin Photo (Gallery)'),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await _uploadChatFacePhoto(
                      source: ImageSource.gallery,
                      forAdmin: true,
                      isGu: isGu,
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined,
                      color: AppColors.primaryMaroon),
                  title: Text(isGu
                      ? 'એડમિન ચેટ ફોટો (કેમેરા)'
                      : 'Set Admin Photo (Camera)'),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await _uploadChatFacePhoto(
                      source: ImageSource.camera,
                      forAdmin: true,
                      isGu: isGu,
                    );
                  },
                ),
                if (adminPhoto != null)
                  ListTile(
                    leading: const Icon(Icons.delete_outline,
                        color: AppColors.errorRed),
                    title: Text(
                      isGu ? 'એડમિન ફોટો હટાવો' : 'Remove Admin Photo',
                      style: const TextStyle(color: AppColors.errorRed),
                    ),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      try {
                        await ref
                            .read(chatRepositoryProvider)
                            .clearAdminChatPhoto();
                        ref.invalidate(adminChatPhotoProvider);
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('$e'),
                              backgroundColor: AppColors.errorRed,
                            ),
                          );
                        }
                      }
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final isGu = l10n.localeName == 'gu';
    final isMember = user?.role == UserRole.member;
    final isSelfCoAdmin = _isSelfCoAdminChat(user);
    final canReply = user != null &&
        (user.role == UserRole.mainAdmin ||
            user.role == UserRole.member ||
            isSelfCoAdmin ||
            (user.role == UserRole.coAdmin &&
                (user.permissions?.canReplyToMemberChats ?? false)));

    final isCoAdminTab = _activeChannel == 'co_admin' ||
        _activeChannel.startsWith('co_admin:');
    final headerTitle = _selectedCoAdminName?.isNotEmpty == true && isCoAdminTab
        ? _selectedCoAdminName!
        : (widget.title?.isNotEmpty == true
            ? widget.title!
            : (isSelfCoAdmin
                ? (isGu ? 'એડમિન સાથે ચેટ' : 'Chat with Admin')
                : (isMember
                    ? (isCoAdminTab
                        ? (isGu ? 'સહ-એડમિન સાથે ચેટ' : 'Chat with Co-Admin')
                        : (isGu
                            ? 'મુખ્ય એડમિન સાથે ચેટ'
                            : 'Chat with Main Admin'))
                    : l10n.chatWithMandal)));

    final cid = _resolvedConversationId;

    String? targetMemberId = isMember ? user?.memberId : widget.memberId;
    if (targetMemberId == null && cid != null && cid.isNotEmpty) {
      final inbox = ref.watch(chatInboxConversationsProvider).valueOrNull ?? [];
      for (final c in inbox) {
        if (c.id == cid) {
          targetMemberId = c.memberId;
          break;
        }
      }
    }

    Member? targetMember;
    if (targetMemberId != null) {
      final members = ref.watch(membersStreamProvider).valueOrNull ?? [];
      for (final m in members) {
        if (m.id == targetMemberId) {
          targetMember = m;
          break;
        }
      }
    }

    final adminPhoto = ref.watch(adminChatPhotoProvider).valueOrNull;
    final memberFaceUrl = targetMember?.displayChatPhotoUrl;
    final headerAvatarUrl = (isMember || isSelfCoAdmin)
        ? (adminPhoto ?? memberFaceUrl)
        : (memberFaceUrl ?? adminPhoto);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: headerTitle,
            subtitle: widget.subtitle,
            actions: [
              if (isMember && adminPhoto != null)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Tooltip(
                    message: isGu ? 'મંડળ / એડમિન' : 'Mandal / Admin',
                    child: Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.goldBright,
                          width: 1.5,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.primaryDarkMaroon,
                        child: ClipOval(
                          child: Image.network(
                            adminPhoto,
                            width: 28,
                            height: 28,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, -0.78),
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.temple_hindu_rounded,
                              size: 15,
                              color: AppColors.goldLight,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Tooltip(
                message: isGu ? 'ચેટ ફેસ ફોટો બદલો' : 'Change Chat Face Photo',
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _openChatPhotoSheet(
                    l10n: l10n,
                    user: user,
                    targetMember: targetMember,
                    targetMemberId: targetMemberId,
                    adminPhoto: adminPhoto,
                  ),
                  child: Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.goldBright,
                        width: 1.6,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primaryDarkMaroon,
                      child: headerAvatarUrl != null
                          ? ClipOval(
                              child: Image.network(
                                headerAvatarUrl,
                                width: 32,
                                height: 32,
                                fit: BoxFit.cover,
                                alignment: const Alignment(0, -0.78),
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.add_a_photo_outlined,
                                  size: 16,
                                  color: AppColors.goldLight,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.add_a_photo_outlined,
                              size: 16,
                              color: AppColors.goldLight,
                            ),
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (value) {
                  if (value == 'photo') {
                    _openChatPhotoSheet(
                      l10n: l10n,
                      user: user,
                      targetMember: targetMember,
                      targetMemberId: targetMemberId,
                      adminPhoto: adminPhoto,
                    );
                    return;
                  }
                  if (cid != null && cid.isNotEmpty) {
                    _confirmClearChat(l10n, cid, value);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'photo',
                    child: Row(
                      children: [
                        const Icon(Icons.face_retouching_natural_outlined,
                            size: 18, color: AppColors.primaryMaroon),
                        const SizedBox(width: 8),
                        Text(
                          isGu
                              ? 'ચેટ ફેસ ફોટો બદલો'
                              : 'Change chat face photo',
                        ),
                      ],
                    ),
                  ),
                  if (cid != null && cid.isNotEmpty)
                    PopupMenuItem(
                      value: 'me',
                      child: Row(
                        children: [
                          const Icon(Icons.cleaning_services_outlined,
                              size: 18, color: AppColors.primaryMaroon),
                          const SizedBox(width: 8),
                          Text(
                            isGu
                                ? 'મારા માટે ચેટ સાફ કરો'
                                : 'Clear chat for me',
                          ),
                        ],
                      ),
                    ),
                  if (cid != null &&
                      cid.isNotEmpty &&
                      user?.role == UserRole.mainAdmin)
                    PopupMenuItem(
                      value: 'everyone',
                      child: Row(
                        children: [
                          const Icon(Icons.delete_forever_outlined,
                              size: 18, color: AppColors.errorRed),
                          const SizedBox(width: 8),
                          Text(
                            isGu
                                ? 'બધા માટે ચેટ ડિલીટ કરો'
                                : 'Delete chat for everyone',
                            style: const TextStyle(color: AppColors.errorRed),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (isMember && widget.conversationId == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          if (_activeChannel == 'main_admin') return;
                          setState(() {
                            _activeChannel = 'main_admin';
                            _resolvedConversationId = null;
                            _initialScrolled = false;
                            _lastMessageCount = 0;
                            _lastMarkedReadLastMsgId = null;
                          });
                          _resolveMemberConversation();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _activeChannel == 'main_admin'
                                ? AppColors.primaryMaroon
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            isGu ? 'મુખ્ય એડમિન' : 'Main Admin',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _activeChannel == 'main_admin'
                                  ? Colors.white
                                  : AppColors.primaryMaroon,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () async {
                          var loadedCoAdmins = ref
                              .read(vibhagCoAdminsProvider)
                              .valueOrNull;
                          if (loadedCoAdmins == null) {
                            try {
                              loadedCoAdmins = await ref
                                  .read(vibhagCoAdminsProvider.future);
                            } catch (_) {
                              loadedCoAdmins = const [];
                            }
                          }
                          final List<Map<String, String>> coAdmins =
                              loadedCoAdmins ?? const [];
                          if (!mounted) return;
                          if (coAdmins.length > 1) {
                            final picked =
                                await showModalBottomSheet<Map<String, String>>(
                              context: context,
                              backgroundColor: AppColors.backgroundWarm,
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(20)),
                              ),
                              builder: (ctx) => SafeArea(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 14, 16, 8),
                                      child: Text(
                                        isGu
                                            ? 'સહ-એડમિન પસંદ કરો'
                                            : 'Select Co-Admin',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15.5,
                                          color: AppColors.primaryMaroon,
                                        ),
                                      ),
                                    ),
                                    ...coAdmins.map(
                                      (ca) => ListTile(
                                        leading: const CircleAvatar(
                                          backgroundColor:
                                              AppColors.royalSapphire,
                                          foregroundColor: Colors.white,
                                          child: Icon(
                                              Icons.support_agent_rounded),
                                        ),
                                        title: Text(ca['name'] ?? 'Co-Admin'),
                                        onTap: () => Navigator.pop(ctx, ca),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                ),
                              ),
                            );
                            if (picked == null || !mounted) return;
                            final ch = 'co_admin:${picked['id']}';
                            setState(() {
                              _activeChannel = ch;
                              _selectedCoAdminName =
                                  '${picked['name']} (${isGu ? 'સહ-એડમિન' : 'Co-Admin'})';
                              _resolvedConversationId = null;
                              _initialScrolled = false;
                              _lastMessageCount = 0;
                              _lastMarkedReadLastMsgId = null;
                            });
                            _resolveMemberConversation();
                            return;
                          }
                          final targetCh = coAdmins.length == 1
                              ? 'co_admin:${coAdmins.first['id']}'
                              : 'co_admin';
                          if (_activeChannel == targetCh) return;
                          setState(() {
                            _activeChannel = targetCh;
                            _selectedCoAdminName = coAdmins.length == 1
                                ? '${coAdmins.first['name']} (${isGu ? 'સહ-એડમિન' : 'Co-Admin'})'
                                : null;
                            _resolvedConversationId = null;
                            _initialScrolled = false;
                            _lastMessageCount = 0;
                            _lastMarkedReadLastMsgId = null;
                          });
                          _resolveMemberConversation();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isCoAdminTab
                                ? AppColors.royalSapphire
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          alignment: Alignment.center,
                          child: Consumer(
                            builder: (context, ref, _) {
                              final coCount = ref
                                      .watch(vibhagCoAdminsProvider)
                                      .valueOrNull
                                      ?.length ??
                                  0;
                              final label = isGu ? 'સહ-એડમિન' : 'Co-Admin';
                              return Text(
                                coCount > 1 ? '$label ▾' : label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: isCoAdminTab
                                      ? Colors.white
                                      : AppColors.royalSapphire,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (isMember && widget.conversationId == null && isCoAdminTab)
            Consumer(
              builder: (context, ref, _) {
                final coAdmins =
                    ref.watch(vibhagCoAdminsProvider).valueOrNull ?? const [];
                if (coAdmins.length <= 1) return const SizedBox.shrink();
                return SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    itemCount: coAdmins.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final ca = coAdmins[i];
                      final caId = ca['id'] ?? '';
                      final caName = ca['name'] ?? 'Co-Admin';
                      final targetCh = 'co_admin:$caId';
                      final selected = _activeChannel == targetCh;
                      return ChoiceChip(
                        avatar: Icon(
                          Icons.support_agent_rounded,
                          size: 16,
                          color: selected
                              ? Colors.white
                              : AppColors.royalSapphire,
                        ),
                        label: Text(
                          caName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                        selected: selected,
                        selectedColor: AppColors.royalSapphire,
                        backgroundColor: AppColors.surfaceWhite,
                        side: BorderSide(
                          color: selected
                              ? AppColors.royalSapphire
                              : AppColors.goldBorder,
                        ),
                        onSelected: (_) {
                          if (_activeChannel == targetCh) return;
                          setState(() {
                            _activeChannel = targetCh;
                            _selectedCoAdminName =
                                '$caName (${isGu ? 'સહ-એડમિન' : 'Co-Admin'})';
                            _resolvedConversationId = null;
                            _initialScrolled = false;
                            _lastMessageCount = 0;
                            _lastMarkedReadLastMsgId = null;
                          });
                          _resolveMemberConversation();
                        },
                      );
                    },
                  ),
                );
              },
            ),
          Expanded(
            child: _resolvingConversation
                ? const Center(child: CircularProgressIndicator())
                : _resolveError != null
                    ? ChatEmptyState(
                        icon: Icons.error_outline,
                        message: 'Error: $_resolveError',
                        actionLabel: l10n.confirm,
                        onAction: _resolveMemberConversation,
                      )
                    : (cid == null || cid.isEmpty)
                        ? ChatEmptyState(
                            icon: Icons.chat_bubble_outline,
                            message: l10n.chatEmptyMessages,
                          )
                        : ref.watch(chatMessagesProvider(cid)).when(
                              data: (rawMessages) {
                                final isMemberSide =
                                    user?.role == UserRole.member ||
                                        isSelfCoAdmin;
                                final messages = rawMessages
                                    .where((m) =>
                                        !m.isHiddenFor(isMember: isMemberSide))
                                    .toList();
                                _maybeMarkRead(cid, messages, user);

                                if (!_initialScrolled && messages.isNotEmpty) {
                                  _initialScrolled = true;
                                  _lastMessageCount = messages.length;
                                  _scrollToBottom(animated: false);
                                } else if (messages.length > _lastMessageCount) {
                                  _lastMessageCount = messages.length;
                                  final nearBottom = !_scrollCtrl.hasClients ||
                                      (_scrollCtrl.position.maxScrollExtent -
                                              _scrollCtrl.offset) <
                                          140;
                                  if (nearBottom) {
                                    _scrollToBottom();
                                  }
                                }

                                if (messages.isEmpty) {
                                  return ChatEmptyState(
                                    icon: Icons.chat_bubble_outline,
                                    message: l10n.chatEmptyMessages,
                                  );
                                }

                                return ListView.builder(
                                  controller: _scrollCtrl,
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 12, 12, 12),
                                  itemCount: messages.length,
                                  itemBuilder: (context, index) {
                                    final msg = messages[index];
                                    final isMine = _isMineMessage(msg, user);
                                    return Animated3DEntrance(
                                      index: index,
                                      child: ChatMessageBubble(
                                        message: msg,
                                        isMine: isMine,
                                        onTap: isMine
                                            ? () => _showMessageInfoSheet(
                                                  l10n,
                                                  msg,
                                                  true,
                                                )
                                            : null,
                                        onLongPress: () =>
                                            _showMessageOptions(l10n, msg, user),
                                      ),
                                    );
                                  },
                                );
                              },
                              loading: () => const Center(
                                child: CircularProgressIndicator(),
                              ),
                              error: (e, _) => ChatEmptyState(
                                icon: Icons.error_outline,
                                message: 'Error: $e',
                                actionLabel: l10n.confirm,
                                onAction: () =>
                                    ref.invalidate(chatMessagesProvider(cid)),
                              ),
                            ),
          ),
          if (cid != null && cid.isNotEmpty)
            canReply
                ? ChatMessageInput(
                    controller: _msgCtrl,
                    isSending: _isSending,
                    onSend: () => _handleSend(l10n),
                    onPickImage: _pickImage,
                    onPickPdf: _pickPdf,
                    onVoiceRecorded: (bytes, name) {
                      setState(() {
                        _pendingAttachmentBytes = bytes;
                        _pendingAttachmentType = 'audio';
                        _pendingAttachmentName = name;
                      });
                      _handleSend(l10n);
                    },
                    pendingAttachmentBytes: _pendingAttachmentBytes,
                    pendingAttachmentType: _pendingAttachmentType,
                    pendingAttachmentName: _pendingAttachmentName,
                    onClearAttachment: () => setState(() {
                      _pendingAttachmentBytes = null;
                      _pendingAttachmentType = null;
                      _pendingAttachmentName = null;
                    }),
                  )
                : SafeArea(
                    top: false,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      color: AppColors.surfaceCream,
                      child: Text(
                        l10n.chatReadOnlyNotice,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
        ],
      ),
      ),
    );
  }
}

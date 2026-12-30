import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../members/data/member_repository.dart';
import '../data/chat_providers.dart';
import '../domain/chat_conversation.dart';
import 'widgets/chat_conversation_tile.dart';
import 'widgets/chat_empty_state.dart';

class ChatInboxScreen extends ConsumerStatefulWidget {
  final String? initialVibhag;
  const ChatInboxScreen({super.key, this.initialVibhag});

  @override
  ConsumerState<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends ConsumerState<ChatInboxScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  late String _vibhagFilter = (widget.initialVibhag == 'A' ||
          widget.initialVibhag == 'B')
      ? widget.initialVibhag!
      : 'ALL'; // 'ALL' | 'A' | 'B'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(chatRepositoryProvider).markMessagesDelivered();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _startNewMemberChat(AppLocalizations l10n) async {
    final isGu = l10n.localeName == 'gu';
    final user = ref.read(currentAppUserProvider).valueOrNull;
    final isMainAdmin = user?.role == UserRole.mainAdmin;
    final members = (ref.read(membersStreamProvider).valueOrNull ?? [])
        .where((m) => m.isActive)
        .toList();
    if (!mounted) return;

    final selectedMember = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        var filter = '';
        var sheetVibhag = isMainAdmin ? _vibhagFilter : (user?.vibhag ?? 'A');
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = members.where((m) {
              if (sheetVibhag != 'ALL' && m.vibhag != sheetVibhag) {
                return false;
              }
              if (filter.isEmpty) return true;
              final q = filter.toLowerCase();
              return m.fullName.toLowerCase().contains(q) ||
                  m.memberNumber.toString().contains(q) ||
                  m.mobileNumber.contains(q);
            }).toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.75,
              maxChildSize: 0.92,
              builder: (_, scrollCtrl) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Text(
                      l10n.chatSelectMember,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (isMainAdmin)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text(isGu ? 'બધા' : 'All'),
                            selected: sheetVibhag == 'ALL',
                            onSelected: (_) =>
                                setSheetState(() => sheetVibhag = 'ALL'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text(isGu ? 'વિભાગ A' : 'Vibhag A'),
                            selected: sheetVibhag == 'A',
                            onSelected: (_) =>
                                setSheetState(() => sheetVibhag = 'A'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text(isGu ? 'વિભાગ B' : 'Vibhag B'),
                            selected: sheetVibhag == 'B',
                            onSelected: (_) =>
                                setSheetState(() => sheetVibhag = 'B'),
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      onChanged: (v) =>
                          setSheetState(() => filter = v.trim()),
                      decoration: InputDecoration(
                        hintText: l10n.chatSearchHint,
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollCtrl,
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final m = filtered[i];
                        return ListTile(
                          leading: CircleAvatar(
                            radius: 21,
                            backgroundColor: AppColors.primaryMaroon,
                            foregroundColor: Colors.white,
                            child: m.displayChatPhotoUrl != null
                                ? ClipOval(
                                    child: Image.network(
                                      m.displayChatPhotoUrl!,
                                      width: 42,
                                      height: 42,
                                      fit: BoxFit.cover,
                                      alignment: const Alignment(0, -0.78),
                                      errorBuilder: (_, __, ___) => Text(
                                        '${m.memberNumber}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  )
                                : Text(
                                    '${m.memberNumber}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                          title: TranslatedText(
                            m.fullName,
                            isPersonName: true,
                            prefix: '${m.memberNumber}. ',
                          ),
                          subtitle: Text(
                              '${m.mobileNumber} • ${isGu ? 'વિભાગ' : 'Vibhag'} ${m.vibhag}'),
                          onTap: () => Navigator.of(ctx).pop(m),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (selectedMember == null || !mounted) return;
    try {
      final cid = await ref.read(chatRepositoryProvider).getOrCreateConversation(
            memberId: selectedMember.id,
            channel: isMainAdmin
                ? 'main_admin'
                : (user?.uid != null ? 'co_admin:${user!.uid}' : 'co_admin'),
          );
      if (!mounted) return;
      context.push(
        '/chat/conversation/$cid',
        extra: {
          'title': '${selectedMember.memberNumber}. ${selectedMember.fullName}',
          'subtitle': selectedMember.mobileNumber,
          'memberId': selectedMember.id,
        },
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

  Future<void> _showInboxDeleteOptions(
    AppLocalizations l10n,
    ChatConversation conv,
    AppUser? user,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final isMainAdmin = user?.role == UserRole.mainAdmin;
    final name = conv.memberName?.isNotEmpty == true
        ? conv.memberName!
        : (isGu ? 'સભ્ય' : 'Member');

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined,
                  color: AppColors.warningOrange),
              title: Text(
                isGu
                    ? '$name — મારા માટે ચેટ સાફ કરો'
                    : '$name — Clear chat for me',
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  await ref.read(chatRepositoryProvider).clearConversation(
                        conversationId: conv.id,
                        mode: 'me',
                      );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                            isGu ? 'ચેટ સાફ થઈ ગઈ' : 'Chat cleared for you'),
                      ),
                    );
                  }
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
            if (isMainAdmin)
              ListTile(
                leading: const Icon(Icons.delete_forever_rounded,
                    color: AppColors.errorRed),
                title: Text(
                  isGu
                      ? '$name — બધા માટે ચેટ ડિલીટ કરો'
                      : '$name — Delete chat for everyone',
                  style: const TextStyle(
                    color: AppColors.errorRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: Text(isGu
                          ? 'બધા માટે ચેટ ડિલીટ કરો?'
                          : 'Delete Chat for Everyone?'),
                      content: Text(isGu
                          ? '$name ની ચેટના બધા મેસેજ બંને બાજુથી ડિલીટ થશે.'
                          : 'All messages with $name will be permanently deleted for both sides.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(dCtx).pop(false),
                          child: Text(l10n.cancel),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.errorRed,
                            minimumSize: const Size(100, 42),
                          ),
                          onPressed: () => Navigator.of(dCtx).pop(true),
                          child: Text(l10n.confirm),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  try {
                    await ref.read(chatRepositoryProvider).clearConversation(
                          conversationId: conv.id,
                          mode: 'everyone',
                        );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(isGu
                              ? 'બધા માટે ચેટ ડિલીટ થઈ'
                              : 'Chat deleted for everyone'),
                        ),
                      );
                    }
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
        ),
      ),
    );
  }

  Future<void> _pickAdminChatPhoto(
    AppLocalizations l10n,
    String? currentAdminPhoto,
  ) async {
    final isGu = l10n.localeName == 'gu';
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.primaryMaroon),
              title: Text(isGu
                  ? 'એડમિન / મંડળનો ચેટ ફોટો ગેલેરીમાંથી મૂકો'
                  : 'Choose Admin Chat Photo (Gallery)'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await _uploadAdminAvatar(ImageSource.gallery, isGu);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined,
                  color: AppColors.primaryMaroon),
              title: Text(isGu
                  ? 'કેમેરાથી એડમિન ચેટ ફોટો લો'
                  : 'Take Admin Chat Photo (Camera)'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await _uploadAdminAvatar(ImageSource.camera, isGu);
              },
            ),
            if (currentAdminPhoto != null)
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: AppColors.errorRed),
                title: Text(
                  isGu ? 'એડમિન ચેટ ફોટો હટાવો' : 'Remove Admin Chat Photo',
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
        ),
      ),
    );
  }

  Future<void> _uploadAdminAvatar(ImageSource source, bool isGu) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 720,
        imageQuality: 84,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await ref
          .read(chatRepositoryProvider)
          .uploadAndSaveAdminChatPhoto(bytes: bytes);
      ref.invalidate(adminChatPhotoProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isGu
              ? 'એડમિનનો ચેટ ફોટો અપડેટ થઈ ગયો ✓'
              : 'Admin chat photo updated ✓'),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final isMainAdmin = user?.role == UserRole.mainAdmin;
    final canBroadcast = user != null &&
        (user.role == UserRole.mainAdmin ||
            (user.role == UserRole.coAdmin &&
                (user.permissions?.canSendChatBroadcast ?? false)));

    final inboxAsync = ref.watch(chatInboxConversationsProvider);
    final allConvs = inboxAsync.valueOrNull ?? const <ChatConversation>[];
    var unreadAll = 0;
    var unreadA = 0;
    var unreadB = 0;
    for (final c in allConvs) {
      unreadAll += c.adminUnreadCount;
      if ((c.memberVibhag ?? 'A') == 'B') {
        unreadB += c.adminUnreadCount;
      } else {
        unreadA += c.adminUnreadCount;
      }
    }

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: l10n.chatInboxTitle,
            actions: [
              Consumer(
                builder: (context, ref, _) {
                  final adminPhoto = ref.watch(adminChatPhotoProvider).valueOrNull;
                  return Tooltip(
                    message: isGu
                        ? 'એડમિન / મંડળ ચેટ ફોટો'
                        : 'Admin / Mandal Chat Photo',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _pickAdminChatPhoto(l10n, adminPhoto),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.goldBright,
                            width: 1.5,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 15,
                          backgroundColor: AppColors.primaryDarkMaroon,
                          child: adminPhoto != null
                              ? ClipOval(
                                  child: Image.network(
                                    adminPhoto,
                                    width: 30,
                                    height: 30,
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
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.mark_chat_read_outlined,
                    color: Colors.white),
                tooltip: isGu
                    ? 'મેસેજ પહોંચ અને વાંચ્યા રિપોર્ટ'
                    : 'Delivery & Read Report',
                onPressed: () => context.push('/chat/reports'),
              ),
              if (canBroadcast)
                IconButton(
                  icon: const Icon(Icons.campaign_outlined, color: Colors.white),
                  tooltip: l10n.chatBroadcastTitle,
                  onPressed: () => context.push('/chat/broadcast'),
                ),
            ],
          ),
          if (isMainAdmin)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(
                        unreadAll > 0
                            ? '${isGu ? 'બધા' : 'All'} ($unreadAll)'
                            : (isGu ? 'બધા' : 'All'),
                      ),
                      selected: _vibhagFilter == 'ALL',
                      onSelected: (_) => setState(() => _vibhagFilter = 'ALL'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        unreadA > 0
                            ? '${isGu ? 'વિભાગ A' : 'Vibhag A'} ($unreadA)'
                            : (isGu ? 'વિભાગ A' : 'Vibhag A'),
                      ),
                      selected: _vibhagFilter == 'A',
                      onSelected: (_) => setState(() => _vibhagFilter = 'A'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        unreadB > 0
                            ? '${isGu ? 'વિભાગ B' : 'Vibhag B'} ($unreadB)'
                            : (isGu ? 'વિભાગ B' : 'Vibhag B'),
                      ),
                      selected: _vibhagFilter == 'B',
                      onSelected: (_) => setState(() => _vibhagFilter = 'B'),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: l10n.chatSearchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: inboxAsync.when(
              data: (conversations) {
                final q = _searchQuery.toLowerCase();
                final filtered = conversations.where((c) {
                  if (!isMainAdmin && !c.isCoAdminChannel) {
                    return false;
                  }
                  final vib = c.memberVibhag ?? 'A';
                  if (isMainAdmin &&
                      _vibhagFilter != 'ALL' &&
                      vib != _vibhagFilter) {
                    return false;
                  }
                  if (!isMainAdmin &&
                      user?.vibhag != null &&
                      vib != user!.vibhag) {
                    return false;
                  }
                  if (q.isEmpty) return true;
                  final name = (c.memberName ?? '').toLowerCase();
                  final numStr = (c.memberNumber ?? '').toString();
                  return name.contains(q) || numStr.contains(q);
                }).toList();

                if (filtered.isEmpty) {
                  return ChatEmptyState(
                    icon: Icons.forum_outlined,
                    message: l10n.chatEmptyInbox,
                  );
                }

                return RefreshIndicator(
                  color: AppColors.primaryMaroon,
                  onRefresh: () async {
                    ref.invalidate(chatInboxConversationsProvider);
                    await Future<void>.delayed(
                      const Duration(milliseconds: 400),
                    );
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 84),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final conv = filtered[index];
                      final title = conv.memberNumber != null
                          ? '${conv.memberNumber}. ${conv.memberName ?? ''}${isMainAdmin && conv.isCoAdminChannel ? (isGu ? ' (સહ-એડમિન ચેટ)' : ' (Co-Admin Chat)') : ''}'
                          : (conv.memberName ?? l10n.chatTitle);
                      return Animated3DEntrance(
                        index: index,
                        child: ChatConversationTile(
                          conversation: conv,
                          onTap: () => context.push(
                            '/chat/conversation/${conv.id}',
                            extra: {
                              'title': title,
                              'memberId': conv.memberId,
                            },
                          ),
                          onLongPress: () =>
                              _showInboxDeleteOptions(l10n, conv, user),
                        ),
                      );
                    },
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ChatEmptyState(
                icon: Icons.error_outline,
                message: 'Error: $e',
                actionLabel: l10n.confirm,
                onAction: () => ref.invalidate(chatInboxConversationsProvider),
              ),
            ),
          ),
        ],
      ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primaryMaroon,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_comment_outlined),
        label: Text(l10n.chatNewConversation),
        onPressed: () => _startNewMemberChat(l10n),
      ),
    );
  }
}

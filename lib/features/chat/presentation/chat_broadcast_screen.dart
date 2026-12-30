import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../data/chat_providers.dart';
import '../data/chat_repository.dart';

class ChatBroadcastScreen extends ConsumerStatefulWidget {
  const ChatBroadcastScreen({super.key});

  @override
  ConsumerState<ChatBroadcastScreen> createState() =>
      _ChatBroadcastScreenState();
}

class _ChatBroadcastScreenState extends ConsumerState<ChatBroadcastScreen> {
  final _titleCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  bool _allActive = true;
  String _vibhagScope = 'ALL'; // 'ALL' | 'A' | 'B'
  final Set<String> _selectedIds = {};
  String _searchQuery = '';
  bool _isSending = false;
  String? _pendingIdempotencyKey;
  Uint8List? _pendingAttachmentBytes;
  String? _pendingAttachmentType;
  String? _pendingAttachmentName;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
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

  Future<void> _sendBroadcast(
    AppLocalizations l10n,
    List<Member> activeMembers,
  ) async {
    final msg = _msgCtrl.text.trim();
    final hasAttachment = _pendingAttachmentBytes != null;
    if (_isSending || (msg.isEmpty && !hasAttachment)) return;

    final targetIds = (!_allActive)
        ? _selectedIds.toList()
        : (_vibhagScope == 'ALL'
            ? null
            : activeMembers
                .where((m) => m.vibhag == _vibhagScope)
                .map((m) => m.id)
                .toList());
    final targetCount = !_allActive
        ? _selectedIds.length
        : (_vibhagScope == 'ALL'
            ? activeMembers.length
            : (targetIds?.length ?? 0));
    if (targetCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.chatSelectMember)),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.chatBroadcastConfirmTitle),
        content: Text(l10n.chatBroadcastConfirmBody(targetCount)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    _pendingIdempotencyKey ??= ChatRepository.generateIdempotencyKey('bc');
    setState(() => _isSending = true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      String? attachmentUrl;
      final attachmentType = _pendingAttachmentType;
      final attachmentName = _pendingAttachmentName;

      if (_pendingAttachmentBytes != null && attachmentType != null) {
        attachmentUrl = await repo.uploadChatAttachment(
          bytes: _pendingAttachmentBytes!,
          folder: 'broadcasts',
          fileName: attachmentName ??
              (attachmentType == 'pdf' ? 'broadcast.pdf' : 'poster.jpg'),
          type: attachmentType,
        );
      }

      final result = await repo.sendBroadcast(
        messageText: msg,
        memberIds: targetIds,
        title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
        idempotencyKey: _pendingIdempotencyKey,
        attachmentUrl: attachmentUrl,
        attachmentType: attachmentType,
        attachmentName: attachmentName,
      );
      _pendingIdempotencyKey = null;
      _pendingAttachmentBytes = null;
      _pendingAttachmentType = null;
      _pendingAttachmentName = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.chatBroadcastSent(result.recipientCount)),
          backgroundColor: AppColors.successGreen,
        ),
      );
      context.pop();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final isMainAdmin = user?.isMainAdmin == true;
    final membersAsync = ref.watch(membersStreamProvider);
    final allActiveMembers =
        (membersAsync.valueOrNull ?? []).where((m) => m.isActive).toList();
    final activeMembers = !isMainAdmin
        ? allActiveMembers.where((m) => m.vibhag == (user?.vibhag ?? 'A')).toList()
        : (_vibhagScope == 'ALL'
            ? allActiveMembers
            : allActiveMembers.where((m) => m.vibhag == _vibhagScope).toList());

    final q = _searchQuery.toLowerCase();
    final filteredMembers = q.isEmpty
        ? activeMembers
        : activeMembers.where((m) {
            return m.fullName.toLowerCase().contains(q) ||
                m.memberNumber.toString().contains(q);
          }).toList();

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.chatBroadcastTitle,
            subtitle: l10n.chatBroadcastSubtitle,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: AppColors.surfaceCream,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _titleCtrl,
                          enabled: !_isSending,
                          decoration: InputDecoration(
                            labelText: l10n.chatBroadcastTitleOptional,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _msgCtrl,
                          enabled: !_isSending,
                          minLines: 3,
                          maxLines: 6,
                          decoration: InputDecoration(
                            labelText: l10n.chatBroadcastMessageLabel,
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isSending ? null : _pickImage,
                                icon: const Icon(Icons.photo_library_outlined,
                                    size: 18),
                                label: Text(
                                  l10n.localeName == 'gu'
                                      ? 'ફોટો / પોસ્ટર'
                                      : 'Photo / Poster',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isSending ? null : _pickPdf,
                                icon: const Icon(Icons.picture_as_pdf_outlined,
                                    size: 18),
                                label: const Text('PDF'),
                              ),
                            ),
                          ],
                        ),
                        if (_pendingAttachmentBytes != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.backgroundWarm,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.goldBorder),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _pendingAttachmentType == 'pdf'
                                      ? Icons.picture_as_pdf_rounded
                                      : Icons.image_outlined,
                                  color: AppColors.primaryMaroon,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _pendingAttachmentName ?? 'Attachment',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: _isSending
                                      ? null
                                      : () => setState(() {
                                            _pendingAttachmentBytes = null;
                                            _pendingAttachmentType = null;
                                            _pendingAttachmentName = null;
                                          }),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (isMainAdmin) ...[
                  Row(
                    children: [
                      ChoiceChip(
                        label: Text(isGu ? 'બધા વિભાગ' : 'All Vibhags'),
                        selected: _vibhagScope == 'ALL',
                        onSelected: (_) => setState(() {
                          _vibhagScope = 'ALL';
                          _selectedIds.clear();
                        }),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(isGu ? 'વિભાગ A' : 'Vibhag A'),
                        selected: _vibhagScope == 'A',
                        onSelected: (_) => setState(() {
                          _vibhagScope = 'A';
                          _selectedIds.clear();
                        }),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(isGu ? 'વિભાગ B' : 'Vibhag B'),
                        selected: _vibhagScope == 'B',
                        onSelected: (_) => setState(() {
                          _vibhagScope = 'B';
                          _selectedIds.clear();
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: Text(
                          '${l10n.chatBroadcastAllActive} (${activeMembers.length})',
                        ),
                        selected: _allActive,
                        onSelected: (_) => setState(() => _allActive = true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: Text(
                          '${l10n.chatBroadcastSelected} (${_selectedIds.length})',
                        ),
                        selected: !_allActive,
                        onSelected: (_) => setState(() => _allActive = false),
                      ),
                    ),
                  ],
                ),
                if (!_allActive) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: InputDecoration(
                      hintText: l10n.chatSearchHint,
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...filteredMembers.map((m) {
                    final checked = _selectedIds.contains(m.id);
                    return CheckboxListTile(
                      dense: true,
                      value: checked,
                      activeColor: AppColors.primaryMaroon,
                      title: TranslatedText(
                        m.fullName,
                        isPersonName: true,
                        prefix: '${m.memberNumber}. ',
                      ),
                      subtitle: Text(m.mobileNumber),
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedIds.add(m.id);
                          } else {
                            _selectedIds.remove(m.id);
                          }
                        });
                      },
                    );
                  }),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton.icon(
                onPressed: _isSending
                    ? null
                    : () => _sendBroadcast(l10n, activeMembers),
                icon: _isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.campaign_outlined),
                label: Text(l10n.chatSend),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../../../core/constants/app_colors.dart';

class ChatMessageInput extends StatefulWidget {
  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;
  final VoidCallback? onPickImage;
  final VoidCallback? onPickPdf;
  final void Function(Uint8List bytes, String fileName)? onVoiceRecorded;
  final Uint8List? pendingAttachmentBytes;
  final String? pendingAttachmentType;
  final String? pendingAttachmentName;
  final VoidCallback? onClearAttachment;

  const ChatMessageInput({
    super.key,
    required this.controller,
    required this.isSending,
    required this.onSend,
    this.onPickImage,
    this.onPickPdf,
    this.onVoiceRecorded,
    this.pendingAttachmentBytes,
    this.pendingAttachmentType,
    this.pendingAttachmentName,
    this.onClearAttachment,
  });

  @override
  State<ChatMessageInput> createState() => _ChatMessageInputState();
}

class _ChatMessageInputState extends State<ChatMessageInput> {
  static const MethodChannel _voiceChannel = MethodChannel('mandal/voice_note');
  bool _isRecording = false;

  @override
  void dispose() {
    if (_isRecording && !kIsWeb) {
      _voiceChannel.invokeMethod('stopRecording').catchError((_) {});
    }
    super.dispose();
  }

  TextEditingController get controller => widget.controller;
  bool get isSending => widget.isSending;
  VoidCallback get onSend => widget.onSend;
  VoidCallback? get onPickImage => widget.onPickImage;
  VoidCallback? get onPickPdf => widget.onPickPdf;
  Uint8List? get pendingAttachmentBytes => widget.pendingAttachmentBytes;
  String? get pendingAttachmentType => widget.pendingAttachmentType;
  String? get pendingAttachmentName => widget.pendingAttachmentName;
  VoidCallback? get onClearAttachment => widget.onClearAttachment;

  Future<void> _toggleVoiceRecording() async {
    if (kIsWeb || widget.onVoiceRecorded == null) return;
    if (!_isRecording) {
      final path = await _voiceChannel.invokeMethod<String>('startRecording');
      if (path != null && mounted) {
        setState(() => _isRecording = true);
      }
    } else {
      final path = await _voiceChannel.invokeMethod<String>('stopRecording');
      if (mounted) setState(() => _isRecording = false);
      if (path != null && path.isNotEmpty) {
        final f = File(path);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          if (bytes.isNotEmpty) {
            widget.onVoiceRecorded!(
              bytes,
              'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
            );
          }
        }
      }
    }
  }

  void _showAttachSheet(BuildContext context, bool isGu) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            if (onPickImage != null)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0x187B1E2B),
                  foregroundColor: AppColors.primaryMaroon,
                  child: Icon(Icons.photo_library_outlined),
                ),
                title: Text(isGu ? 'ફોટો / પોસ્ટર મોકલો' : 'Send Photo / Poster'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onPickImage?.call();
                },
              ),
            if (onPickPdf != null)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0x187B1E2B),
                  foregroundColor: AppColors.primaryMaroon,
                  child: Icon(Icons.picture_as_pdf_outlined),
                ),
                title: Text(isGu ? 'PDF દસ્તાવેજ મોકલો' : 'Send PDF Document'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onPickPdf?.call();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final hasAttachment = pendingAttachmentBytes != null;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceWhite,
          border: Border(
            top: BorderSide(
              color: AppColors.goldBorder.withValues(alpha: 0.7),
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasAttachment)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.goldBorder.withValues(alpha: 0.75),
                  ),
                ),
                child: Row(
                  children: [
                    if (pendingAttachmentType == 'image')
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          pendingAttachmentBytes!,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                      )
                    else
                      const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: AppColors.primaryMaroon,
                        size: 28,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        pendingAttachmentName ??
                            (pendingAttachmentType == 'pdf' ? 'Document.pdf' : 'Photo'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: isSending ? null : onClearAttachment,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (onPickImage != null || onPickPdf != null)
                  IconButton(
                    icon: const Icon(
                      Icons.attach_file_rounded,
                      color: AppColors.primaryMaroon,
                    ),
                    tooltip: isGu ? 'ફોટો કે PDF ઉમેરો' : 'Attach Photo or PDF',
                    onPressed:
                        isSending ? null : () => _showAttachSheet(context, isGu),
                  ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    enabled: !isSending,
                    decoration: InputDecoration(
                      hintText: l10n.chatTypeMessage,
                      filled: true,
                      fillColor: AppColors.backgroundWarm,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide(
                          color: AppColors.goldBorder.withValues(alpha: 0.8),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide(
                          color: AppColors.goldBorder.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (widget.onVoiceRecorded != null && !kIsWeb) ...[
                  SizedBox(
                    height: 44,
                    width: 44,
                    child: Material(
                      color: _isRecording
                          ? AppColors.errorRed
                          : AppColors.primaryMaroon.withValues(alpha: 0.12),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: isSending ? null : _toggleVoiceRecording,
                        child: Icon(
                          _isRecording
                              ? Icons.stop_rounded
                              : Icons.mic_rounded,
                          color: _isRecording
                              ? Colors.white
                              : AppColors.primaryMaroon,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                SizedBox(
                  height: 46,
                  width: 46,
                  child: Material(
                    color: isSending
                        ? AppColors.primaryMaroon.withValues(alpha: 0.5)
                        : AppColors.primaryMaroon,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: isSending ? null : onSend,
                      child: Center(
                        child: isSending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

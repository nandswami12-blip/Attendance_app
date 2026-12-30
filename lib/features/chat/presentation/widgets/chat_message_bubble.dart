import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/l10n/data_translator.dart';
import '../../domain/chat_message.dart';

class ChatMessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMine;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.onTap,
    this.onLongPress,
  });

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final mm = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')} $hour12:$mm $period';
  }

  /// Normalizes any embedded 24-hour times in event notices (e.g. `સમય: 23:14`)
  /// into readable 12-hour AM/PM format (`સમય: 11:14 PM`).
  String _normalizeTimesTo12Hour(String text) {
    return text.replaceAllMapped(
      RegExp(
        r'((?:સમય|Time)\s*:\s*)(\d{1,2}):(\d{2})(?!\s*(?:AM|PM|am|pm))',
      ),
      (m) {
        final label = m.group(1) ?? '';
        final h = int.tryParse(m.group(2) ?? '');
        final min = int.tryParse(m.group(3) ?? '');
        if (h == null || min == null || h > 23 || min > 59) return m.group(0)!;
        final period = h >= 12 ? 'PM' : 'AM';
        final h12 = h % 12 == 0 ? 12 : h % 12;
        return '$label$h12:${min.toString().padLeft(2, '0')} $period';
      },
    );
  }

  String? _typeBadgeLabel(AppLocalizations l10n) {
    switch (message.messageType) {
      case ChatMessageType.broadcast:
        return l10n.chatBroadcastBadge;
      case ChatMessageType.eventNew:
      case ChatMessageType.eventUpdate:
      case ChatMessageType.eventCancelled:
        return l10n.chatEventBadge;
      case ChatMessageType.absentReminder:
        return l10n.chatReminderBadge;
      case ChatMessageType.birthdayWish:
        return l10n.localeName == 'gu' ? '🎂 જન્મદિવસ શુભેચ્છા' : '🎂 Birthday';
      case ChatMessageType.text:
      case ChatMessageType.system:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final badge = _typeBadgeLabel(l10n);

    final bgColor = isMine ? AppColors.primaryMaroon : AppColors.surfaceWhite;
    final textColor = isMine ? Colors.white : AppColors.textPrimary;
    final metaColor = isMine
        ? Colors.white.withValues(alpha: 0.78)
        : AppColors.textSecondary;

    final isGu = l10n.localeName == 'gu';

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: GestureDetector(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 8),
          decoration: BoxDecoration(
            gradient: isMine
                ? const LinearGradient(
                    colors: AppColors.maroonRoyalGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : const LinearGradient(
                    colors: AppColors.royalIvoryCardGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMine ? 18 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 18),
            ),
            border: Border.all(
              color: isMine
                  ? AppColors.goldBright.withValues(alpha: 0.65)
                  : AppColors.goldBright,
              width: 1.25,
            ),
            boxShadow: [
              BoxShadow(
                color: isMine
                    ? AppColors.primaryDarkMaroon.withValues(alpha: 0.25)
                    : AppColors.goldDeep.withValues(alpha: 0.22),
                blurRadius: 7,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isMine &&
                  (message.senderName?.isNotEmpty == true || badge != null))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (message.senderName?.isNotEmpty == true)
                        Flexible(
                          child: Text(
                            message.senderName!,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                        ),
                      if (badge != null) ...[
                        if (message.senderName?.isNotEmpty == true)
                          const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accentGold.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDarkMaroon,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (isMine && badge != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.accentGold,
                      ),
                    ),
                  ),
                ),
              if (message.deletedForEveryone)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.block_rounded,
                      size: 15,
                      color: metaColor,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isGu
                            ? 'આ મેસેજ ડિલીટ કરવામાં આવ્યો છે'
                            : 'This message was deleted',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontStyle: FontStyle.italic,
                          color: metaColor,
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                if (message.isImageAttachment) ...[
                GestureDetector(
                  onTap: () {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => Dialog(
                        backgroundColor: Colors.black,
                        insetPadding: const EdgeInsets.all(12),
                        child: Stack(
                          children: [
                            InteractiveViewer(
                              child: Image.network(
                                message.attachmentUrl!,
                                fit: BoxFit.contain,
                              ),
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: IconButton(
                                icon: const Icon(Icons.close,
                                    color: Colors.white),
                                onPressed: () => Navigator.of(ctx).pop(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxHeight: 220,
                        minWidth: 160,
                      ),
                      child: Image.network(
                        message.attachmentUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Padding(
                          padding: EdgeInsets.all(12),
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ] else if (message.isPdfAttachment) ...[
                InkWell(
                  onTap: () => launchUrl(
                    Uri.parse(message.attachmentUrl!),
                    mode: LaunchMode.externalApplication,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isMine
                          ? Colors.white.withValues(alpha: 0.14)
                          : AppColors.surfaceCream,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.goldBorder.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.picture_as_pdf_rounded,
                          color: isMine ? Colors.white : AppColors.primaryMaroon,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            message.attachmentName ?? 'Document.pdf',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                          color: metaColor,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (message.isAudioAttachment) ...[
                _VoiceNotePlayerChip(
                  url: message.attachmentUrl!,
                  isMine: isMine,
                  isGu: isGu,
                ),
                const SizedBox(height: 6),
              ],
              if (!message.deletedForEveryone &&
                  !(message.isImageAttachment &&
                      message.messageText == '📷 Photo') &&
                  !(message.isAudioAttachment &&
                      message.messageText == '🎤 Voice Message') &&
                  !(message.isPdfAttachment &&
                      message.messageText ==
                          (message.attachmentName ?? '📄 PDF Document')))
                TranslatedText(
                  _normalizeTimesTo12Hour(message.messageText),
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.35,
                    color: textColor,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    _formatTimestamp(message.createdAt),
                    style: TextStyle(fontSize: 10.5, color: metaColor),
                  ),
                  if (isMine) ...[
                    const SizedBox(width: 4),
                    Icon(
                      message.isDelivered ? Icons.done_all : Icons.done,
                      size: 15,
                      color: message.isRead
                          ? const Color(0xFF4FC3F7)
                          : message.isDelivered
                              ? Colors.white.withValues(alpha: 0.85)
                              : Colors.white.withValues(alpha: 0.62),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _VoiceNotePlayerChip extends StatefulWidget {
  final String url;
  final bool isMine;
  final bool isGu;

  const _VoiceNotePlayerChip({
    required this.url,
    required this.isMine,
    required this.isGu,
  });

  @override
  State<_VoiceNotePlayerChip> createState() => _VoiceNotePlayerChipState();
}

class _VoiceNotePlayerChipState extends State<_VoiceNotePlayerChip> {
  static const MethodChannel _voiceChannel = MethodChannel('mandal/voice_note');
  bool _playing = false;

  @override
  void dispose() {
    if (_playing) {
      _voiceChannel.invokeMethod('stopAudio').catchError((_) {});
    }
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _voiceChannel.invokeMethod('stopAudio');
      if (mounted) setState(() => _playing = false);
    } else {
      setState(() => _playing = true);
      await _voiceChannel.invokeMethod('playAudioUrl', {'url': widget.url});
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isMine ? Colors.white : AppColors.primaryMaroon;
    return InkWell(
      onTap: _togglePlay,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: widget.isMine
              ? Colors.white.withValues(alpha: 0.14)
              : AppColors.backgroundWarm,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.isMine ? Colors.white24 : AppColors.goldBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _playing ? Icons.stop_circle_rounded : Icons.play_circle_fill,
              color: fg,
              size: 26,
            ),
            const SizedBox(width: 8),
            Text(
              _playing
                  ? (widget.isGu ? 'ચાલુ છે (બંધ કરો)' : 'Playing (Stop)')
                  : (widget.isGu ? '🎤 વોઇસ મેસેજ સાંભળો' : '🎤 Play Voice Note'),
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

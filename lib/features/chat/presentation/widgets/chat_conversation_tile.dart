import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/l10n/data_translator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_ui.dart';
import '../../domain/chat_conversation.dart';

class ChatConversationTile extends StatelessWidget {
  final ChatConversation conversation;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const ChatConversationTile({
    super.key,
    required this.conversation,
    required this.onTap,
    this.onLongPress,
  });

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final now = DateTime.now();
    final sameDay = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (sameDay) {
      final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
      final mm = local.minute.toString().padLeft(2, '0');
      final period = local.hour >= 12 ? 'PM' : 'AM';
      return '$h12:$mm $period';
    }
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = conversation.adminUnreadCount > 0;
    final displayName = conversation.memberName?.isNotEmpty == true
        ? conversation.memberName!
        : 'Member';
    final numberLabel = conversation.memberNumber != null
        ? '#${conversation.memberNumber}'
        : '';

    return RoyalFiligreeCard(
      borderRadius: 16,
      cornerLength: 12,
      borderColor: hasUnread ? AppColors.goldBright : AppColors.goldBorder,
      glowColor: hasUnread ? AppColors.kesarGlow : AppColors.primaryMaroon,
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        leading: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: AppColors.goldMetallicGradient,
            ),
            boxShadow: [
              if (hasUnread)
                BoxShadow(
                  color: AppColors.kesarGlow.withValues(alpha: 0.45),
                  blurRadius: 8,
                ),
            ],
          ),
          child: CircleAvatar(
            radius: 23,
            backgroundColor: AppColors.primaryMaroon,
            foregroundColor: AppColors.goldLight,
            child: conversation.displayPhotoUrl != null
                ? ClipOval(
                    child: Image.network(
                      conversation.displayPhotoUrl!,
                      width: 46,
                      height: 46,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.78),
                      errorBuilder: (_, __, ___) => Text(
                        conversation.memberNumber != null
                            ? '${conversation.memberNumber}'
                            : displayName.characters.first.toUpperCase(),
                        style: RoyalFonts.display(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ),
                  )
                : Text(
                    conversation.memberNumber != null
                        ? '${conversation.memberNumber}'
                        : displayName.characters.first.toUpperCase(),
                    style: RoyalFonts.display(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.goldLight,
                    ),
                  ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: TranslatedText(
                displayName,
                isPersonName: true,
                prefix: numberLabel.isNotEmpty ? '$numberLabel • ' : '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RoyalFonts.display(
                  fontSize: 14.2,
                  fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                  color: AppColors.isDark(context)
                      ? AppColors.goldLight
                      : AppColors.primaryMaroon,
                ),
              ),
            ),
            if (conversation.memberVibhag?.isNotEmpty == true) ...[
              const SizedBox(width: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: conversation.memberVibhag == 'B'
                      ? AppColors.primaryMaroon.withValues(alpha: 0.12)
                      : AppColors.accentGold.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  conversation.memberVibhag!,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryMaroon,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Text(
              _formatTime(conversation.lastMessageAt),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                color:
                    hasUnread ? AppColors.primaryMaroon : AppColors.textSecondary,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            children: [
              if (conversation.lastSenderRole != null &&
                  conversation.lastSenderRole != 'member' &&
                  conversation.lastMessagePreview?.isNotEmpty == true) ...[
                Icon(
                  conversation.isLastMessageDelivered
                      ? Icons.done_all
                      : Icons.done,
                  size: 15,
                  color: conversation.isLastMessageRead
                      ? const Color(0xFF0284C7)
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: conversation.lastMessagePreview?.isNotEmpty == true
                    ? TranslatedText(
                        conversation.lastMessagePreview!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              hasUnread ? FontWeight.w600 : FontWeight.normal,
                          color: hasUnread
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      )
                    : Text(
                        '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              hasUnread ? FontWeight.w600 : FontWeight.normal,
                          color: hasUnread
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
              ),
              if (hasUnread) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryMaroon,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${conversation.adminUnreadCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

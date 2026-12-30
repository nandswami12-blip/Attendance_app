import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_ui.dart';
import '../data/notification_service.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    markAllNotificationsRead();
  }

  @override
  Widget build(BuildContext context) {
    final notifsAsync = ref.watch(appNotificationsStreamProvider);
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(title: isGu ? 'નોટિફિકેશન્સ' : 'Notifications'),
          Expanded(
            child: notifsAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return RefreshIndicator(
                    color: AppColors.primaryMaroon,
                    onRefresh: () async {
                      ref.invalidate(appNotificationsStreamProvider);
                      await Future<void>.delayed(
                        const Duration(milliseconds: 400),
                      );
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        EmptyStateView(
                          icon: Icons.notifications_none_outlined,
                          message: isGu
                              ? 'હજુ સુધી કોઈ નોટિફિકેશન નથી'
                              : 'No notifications yet',
                        ),
                      ],
                    ),
                  );
                }
                return RefreshIndicator(
                  color: AppColors.primaryMaroon,
                  onRefresh: () async {
                    ref.invalidate(appNotificationsStreamProvider);
                    await Future<void>.delayed(
                      const Duration(milliseconds: 400),
                    );
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final n = items[index];
                    final timeStr = DateFormat('dd MMM yyyy • hh:mm a')
                        .format(n.createdAt.toLocal());
                    return Animated3DEntrance(
                      index: index,
                      child: RoyalFiligreeCard(
                        cornerLength: 12,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                AppColors.primaryMaroon.withValues(alpha: 0.12),
                            foregroundColor: AppColors.primaryMaroon,
                            child: const Icon(Icons.campaign_outlined),
                          ),
                          title: TranslatedText(
                            n.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: TranslatedText(
                            n.body,
                            suffix: '\n$timeStr',
                          ),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(
                            n.title.startsWith('🎬')
                                ? '/videos'
                                : (n.eventId != null
                                    ? '/events/${n.eventId}'
                                    : (n.title.startsWith('📸')
                                        ? '/gallery'
                                        : '/events')),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyStateView(
                icon: Icons.error_outline,
                message: 'Error: $e',
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

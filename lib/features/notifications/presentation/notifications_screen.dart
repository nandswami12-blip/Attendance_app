import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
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

    return Scaffold(
      body: Column(
        children: [
          const CurvedMaroonHeader(title: 'Notifications'),
          Expanded(
            child: notifsAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.notifications_none_outlined,
                    message: 'No notifications yet',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final n = items[index];
                    final timeStr = DateFormat('dd MMM yyyy • hh:mm a')
                        .format(n.createdAt.toLocal());
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.primaryMaroon.withValues(alpha: 0.12),
                          foregroundColor: AppColors.primaryMaroon,
                          child: const Icon(Icons.campaign_outlined),
                        ),
                        title: Text(
                          n.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text('${n.body}\n$timeStr'),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/events'),
                      ),
                    );
                  },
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
    );
  }
}

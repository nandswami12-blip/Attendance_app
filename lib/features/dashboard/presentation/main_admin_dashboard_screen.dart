import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';

class MainAdminDashboardScreen extends ConsumerStatefulWidget {
  const MainAdminDashboardScreen({super.key});

  @override
  ConsumerState<MainAdminDashboardScreen> createState() =>
      _MainAdminDashboardScreenState();
}

class _MainAdminDashboardScreenState
    extends ConsumerState<MainAdminDashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  String _countdownLabel(String dateStr) {
    final dt = DateTime.tryParse(dateStr);
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff > 1) return 'In $diff days';
    return '';
  }

  Future<void> _onRefresh() async {
    ref.invalidate(membersStreamProvider);
    ref.invalidate(eventsStreamProvider);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final members = ref.watch(membersStreamProvider).valueOrNull ?? [];
    final events = ref.watch(eventsStreamProvider).valueOrNull ?? [];

    final activeCount = members.where((m) => m.isActive).length;

    final upcomingEvents = events
        .where((e) => e.status == EventStatus.planned)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final nextEvent = upcomingEvents.isNotEmpty ? upcomingEvents.first : null;
    final countdown = nextEvent != null ? _countdownLabel(nextEvent.date) : '';

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        backgroundColor: AppColors.backgroundWarm,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primaryMaroon, AppColors.primaryDarkMaroon],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const MandalLogo(size: 56, showBorder: false),
                  const SizedBox(height: 10),
                  Text(
                    user?.name ?? l10n.roleMainAdmin,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    l10n.roleMainAdmin,
                    style: const TextStyle(
                      color: AppColors.accentGold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('Videos'),
              onTap: () {
                Navigator.pop(context);
                context.push('/videos');
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: Text(l10n.settings),
              onTap: () {
                Navigator.pop(context);
                context.push('/settings');
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(l10n.changePassword),
              onTap: () {
                Navigator.pop(context);
                context.push('/change-password');
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: LanguageTogglePill(),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Top Maroon Header Bar
          Container(
            color: AppColors.primaryMaroon,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.menu, color: Colors.white),
                      onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                    ),
                    Expanded(
                      child: Text(
                        l10n.appTitle,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const NotificationBellButton(),
                  ],
                ),
              ),
            ),
          ),

          Expanded(
            child: RefreshIndicator(
              onRefresh: _onRefresh,
              color: AppColors.primaryMaroon,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const HomeBannerSlider(),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                    child: GoldOrnamentDivider(
                      label: '"${l10n.jaySwaminarayan.replaceAll('|', '').trim()}"',
                    ),
                  ),

                  // 1-Line Live Summary Pill
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AppColors.goldBorder.withValues(alpha: 0.8),
                        ),
                      ),
                      child: SupabaseConfig.isConfigured
                          ? StreamBuilder<List<Map<String, dynamic>>>(
                              stream: Supabase.instance.client
                                  .from('users')
                                  .stream(primaryKey: ['id'])
                                  .eq('role', 'co_admin'),
                              builder: (context, snap) {
                                final coCount = (snap.data ?? []).length;
                                return Text(
                                  '${l10n.activeMembers}: $activeCount  •  ${l10n.totalCoAdmins}: $coCount',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryMaroon,
                                  ),
                                );
                              },
                            )
                          : Text(
                              '${l10n.activeMembers}: $activeCount',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryMaroon,
                              ),
                            ),
                    ),
                  ),

                  // 1-Line Mandal Notice Strip
                  if (nextEvent != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accentGold.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.campaign_outlined,
                              size: 16,
                              color: AppColors.primaryMaroon,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${nextEvent.name}: ${nextEvent.date} • ${nextEvent.time} (${nextEvent.venue})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Balanced 3x3 Gold-Bordered Action Grid (9 tiles)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.count(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.02,
                      children: [
                        ActionGridTile(
                          icon: Icons.event_available_outlined,
                          label: l10n.attendance,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/attendance'),
                        ),
                        ActionGridTile(
                          icon: Icons.calendar_month_outlined,
                          label: l10n.events,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/events'),
                        ),
                        ActionGridTile(
                          icon: Icons.groups_outlined,
                          label: l10n.members,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/members'),
                        ),
                        ActionGridTile(
                          icon: Icons.analytics_outlined,
                          label: l10n.attendanceDashboard,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/attendance-dashboard'),
                        ),
                        ActionGridTile(
                          icon: Icons.bar_chart_rounded,
                          label: l10n.reports,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/reports'),
                        ),
                        ActionGridTile(
                          icon: Icons.admin_panel_settings_outlined,
                          label: l10n.totalCoAdmins,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/admin/co-admins'),
                        ),
                        ActionGridTile(
                          icon: Icons.history_edu_outlined,
                          label: l10n.activityLog,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/admin/activity-logs'),
                        ),
                        ActionGridTile(
                          icon: Icons.backup_outlined,
                          label: l10n.backupRestore,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/admin/backup'),
                        ),
                        ActionGridTile(
                          icon: Icons.photo_library_outlined,
                          label: 'Gallery',
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/gallery'),
                        ),
                      ],
                    ),
                  ),

                  // Upcoming Events Maroon Card with Countdown & Quick Take Attendance
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.primaryMaroon,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: AppColors.accentGold, width: 1.2),
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                l10n.upcomingEvents,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (countdown.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentGold,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    countdown,
                                    style: const TextStyle(
                                      color: AppColors.primaryDarkMaroon,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceWhite,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: ListTile(
                              leading: const Icon(
                                Icons.calendar_today_outlined,
                                color: AppColors.primaryMaroon,
                              ),
                              title: Text(
                                nextEvent?.name ?? l10n.noUpcomingEvents,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: nextEvent != null
                                  ? Text(
                                      '${nextEvent.date} • ${nextEvent.time}')
                                  : null,
                              trailing: nextEvent != null
                                  ? TextButton(
                                      onPressed: () => context.push(
                                        '/events/${nextEvent.id}/attendance',
                                        extra: nextEvent,
                                      ),
                                      child: Text(
                                        l10n.takeAttendance,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    )
                                  : const Icon(Icons.chevron_right),
                              onTap: nextEvent != null
                                  ? () => context.push(
                                        '/events/${nextEvent.id}',
                                        extra: nextEvent,
                                      )
                                  : () => context.push('/events'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        onDestinationSelected: (idx) {
          if (idx == 1) context.push('/events');
          if (idx == 2) context.push('/gallery');
          if (idx == 3) context.push('/settings');
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l10n.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.event_outlined),
            label: l10n.events,
          ),
          const NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            label: 'Gallery',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: l10n.settings,
          ),
        ],
      ),
    );
  }
}

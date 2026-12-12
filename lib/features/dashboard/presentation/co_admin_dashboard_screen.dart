import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';

class CoAdminDashboardScreen extends ConsumerStatefulWidget {
  const CoAdminDashboardScreen({super.key});

  @override
  ConsumerState<CoAdminDashboardScreen> createState() =>
      _CoAdminDashboardScreenState();
}

class _CoAdminDashboardScreenState
    extends ConsumerState<CoAdminDashboardScreen> {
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
    ref.invalidate(eventsStreamProvider);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final perms = user?.permissions ?? const CoAdminPermissions();
    final events = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final upcoming =
        events.where((e) => e.status == EventStatus.planned).toList();
    final nextEvent = upcoming.isNotEmpty ? upcoming.first : null;
    final countdown = nextEvent != null ? _countdownLabel(nextEvent.date) : '';

    final permittedTiles = <Widget>[];
    if (perms.canTakeAttendance) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.event_available_outlined,
          label: l10n.attendance,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/attendance'),
        ),
      );
    }
    if (perms.canCreateEvent || perms.canEditEvent) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.calendar_month_outlined,
          label: l10n.events,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/events'),
        ),
      );
    }
    if (perms.canAddMember || perms.canEditMember) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.groups_outlined,
          label: l10n.members,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/members'),
        ),
      );
    }
    if (perms.canViewReports) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.bar_chart_rounded,
          label: l10n.reports,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/reports'),
        ),
      );
    }
    if (perms.canPrepareReminders) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.notifications_active_outlined,
          label: l10n.permPrepareReminders,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/events'),
        ),
      );
    }
    permittedTiles.add(
      ActionGridTile(
        icon: Icons.settings_outlined,
        label: l10n.settings,
        color: AppColors.primaryMaroon,
        onTap: () => context.push('/settings'),
      ),
    );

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
                    user?.name ?? l10n.roleCoAdmin,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    l10n.roleCoAdmin,
                    style: const TextStyle(
                      color: AppColors.accentGold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: Text(l10n.settings),
              onTap: () {
                Navigator.pop(context);
                context.push('/settings');
              },
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                l10n.permissions,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.primaryMaroon,
                ),
              ),
            ),
            if (perms.canAddMember)
              ListTile(dense: true, leading: const Icon(Icons.check, size: 18, color: AppColors.successGreen), title: Text(l10n.permAddMember)),
            if (perms.canEditMember)
              ListTile(dense: true, leading: const Icon(Icons.check, size: 18, color: AppColors.successGreen), title: Text(l10n.permEditMember)),
            if (perms.canCreateEvent)
              ListTile(dense: true, leading: const Icon(Icons.check, size: 18, color: AppColors.successGreen), title: Text(l10n.permCreateEvent)),
            if (perms.canTakeAttendance)
              ListTile(dense: true, leading: const Icon(Icons.check, size: 18, color: AppColors.successGreen), title: Text(l10n.permTakeAttendance)),
            if (perms.canViewReports)
              ListTile(dense: true, leading: const Icon(Icons.check, size: 18, color: AppColors.successGreen), title: Text(l10n.permViewReports)),
            if (perms.canPrepareReminders)
              ListTile(dense: true, leading: const Icon(Icons.check, size: 18, color: AppColors.successGreen), title: Text(l10n.permPrepareReminders)),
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
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                    child: GoldOrnamentDivider(
                      label: '"${l10n.jaySwaminarayan.replaceAll('|', '').trim()}"',
                    ),
                  ),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.count(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.02,
                      children: permittedTiles,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.primaryMaroon,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.accentGold, width: 1.2),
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
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: nextEvent != null
                                  ? Text('${nextEvent.date} • ${nextEvent.time}')
                                  : null,
                              trailing: const Icon(Icons.chevron_right),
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
    );
  }
}

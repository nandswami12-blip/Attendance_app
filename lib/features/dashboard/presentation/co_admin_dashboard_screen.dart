import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/models/app_user.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/app_magic.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_providers.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import 'widgets/birthday_and_notice_widgets.dart';

class CoAdminDashboardScreen extends ConsumerStatefulWidget {
  const CoAdminDashboardScreen({super.key});

  @override
  ConsumerState<CoAdminDashboardScreen> createState() =>
      _CoAdminDashboardScreenState();
}

class _CoAdminDashboardScreenState
    extends ConsumerState<CoAdminDashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.checkOnce(context);
    });
  }

  String _countdownLabel(String dateStr, {required bool isGu}) {
    final dt = DateTime.tryParse(dateStr);
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return isGu ? 'આજે' : 'Today';
    if (diff == 1) return isGu ? 'આવતીકાલે' : 'Tomorrow';
    if (diff > 1) return isGu ? '$diff દિવસમાં' : 'In $diff days';
    return '';
  }

  Future<void> _onRefresh() async {
    HapticFeedback.mediumImpact();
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
    final countdown = nextEvent != null
        ? _countdownLabel(nextEvent.date, isGu: l10n.localeName == 'gu')
        : '';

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
          color: AppColors.secondarySaffron,
          onTap: () => context.push('/events'),
        ),
      );
    }
    if (perms.canAddMember || perms.canEditMember) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.groups_outlined,
          label: l10n.members,
          color: AppColors.royalEmerald,
          onTap: () => context.push('/members'),
        ),
      );
    }
    if (perms.canViewReports) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.bar_chart_rounded,
          label: l10n.reports,
          color: AppColors.royalSapphire,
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
    if (perms.canViewMemberChats || perms.canReplyToMemberChats) {
      final unread = ref.watch(totalUnreadChatCountProvider);
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.forum_outlined,
          label: unread > 0
              ? '${l10n.chatInboxTitle} ($unread)'
              : l10n.chatInboxTitle,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/chat'),
        ),
      );
    } else if (perms.canSendChatBroadcast) {
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.campaign_outlined,
          label: l10n.chatBroadcastTitle,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/chat/broadcast'),
        ),
      );
    }
    if (user?.memberId != null && user!.memberId!.isNotEmpty) {
      final adminUnread = ref.watch(myAdminChatUnreadCountProvider);
      final isGu = l10n.localeName == 'gu';
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.support_agent_rounded,
          label: adminUnread > 0
              ? '${isGu ? 'એડમિન ચેટ' : 'Admin Chat'} ($adminUnread)'
              : (isGu ? 'એડમિન ચેટ' : 'Admin Chat'),
          color: AppColors.royalSapphire,
          onTap: () => context.push('/my-chat'),
        ),
      );
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.qr_code_scanner_rounded,
          label: isGu ? 'QR સ્કેન હાજરી' : 'Scan QR',
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/scan-attendance'),
        ),
      );
      permittedTiles.add(
        ActionGridTile(
          icon: Icons.fact_check_outlined,
          label: l10n.myAttendance,
          color: AppColors.primaryMaroon,
          onTap: () => context.push('/my-attendance'),
        ),
      );
    }
    permittedTiles.add(
      ActionGridTile(
        icon: Icons.volunteer_activism_outlined,
        label: l10n.localeName == 'gu' ? 'સેવા વ્યવસ્થા' : 'Seva Roster',
        color: AppColors.primaryMaroon,
        onTap: () => context.push('/seva'),
      ),
    );
    permittedTiles.add(
      ActionGridTile(
        icon: Icons.auto_stories_rounded,
        label: l10n.localeName == 'gu' ? 'નિયમ ડાયરી' : 'Niyam Diary',
        color: AppColors.royalEmerald,
        onTap: () => context.push('/niyam-diary'),
      ),
    );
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
        backgroundColor: AppColors.canvasBg(context),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            RoyalDrawerHeader(
              name: user?.name ?? l10n.roleCoAdmin,
              roleLabel: l10n.roleCoAdmin,
              logo: const MandalLogo(size: 58, showBorder: false),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                l10n.permissions,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.isDark(context)
                      ? AppColors.goldLight
                      : AppColors.primaryMaroon,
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
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: l10n.appTitle,
              leading: GoldMedallionIconButton(
                icon: Icons.menu_rounded,
                onPressed: () => _scaffoldKey.currentState?.openDrawer(),
              ),
              actions: [
                GoldMedallionIconButton(
                  icon: AppColors.isDark(context)
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_outlined,
                  tooltip: l10n.localeName == 'gu'
                      ? 'લાઇટ / ડાર્ક થીમ'
                      : 'Light / Dark Theme',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref.read(themeControllerProvider.notifier).toggle();
                  },
                ),
                const SizedBox(width: 6),
                const NotificationBellButton(),
              ],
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
                    MagicEntrance(
                      index: 0,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: const Color(0xFFEAEAEF),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.045),
                              offset: const Offset(0, 6),
                              blurRadius: 18,
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const MagicPulseDot(),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: AppColors.primaryMaroon
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.event_available_rounded,
                                size: 18,
                                color: AppColors.primaryMaroon,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TranslatedText(
                                    nextEvent.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textMain(context),
                                    ),
                                  ),
                                  Text(
                                    '${nextEvent.date} • ${nextEvent.time} (${nextEvent.venue})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (countdown.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryMaroon
                                      .withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  countdown,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryMaroon,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    ),
                  MagicEntrance(
                    index: 1,
                    child: DailyNoticeCard(
                      canEdit: perms.canCreateEvent || perms.canEditEvent,
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      final allMembers =
                          ref.watch(membersStreamProvider).valueOrNull ??
                              const [];
                      final myVibhag = user?.vibhag == 'B' ? 'B' : 'A';
                      final vibhagActiveMembers = allMembers
                          .where((m) => m.isActive && m.vibhag == myVibhag)
                          .toList();
                      return Column(
                        children: [
                          TodayBirthdaysCard(
                            activeMembers: vibhagActiveMembers,
                          ),
                          TomorrowBirthdaysCard(
                            activeMembers: vibhagActiveMembers,
                          ),
                          MonthlyBirthdaysQuickCard(
                            activeMembers: vibhagActiveMembers,
                          ),
                        ],
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.count(
                      crossAxisCount: AppResponsive.dashboardColumns(context),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio:
                          AppResponsive.dashboardAspectRatio(context),
                      children: permittedTiles,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: RoyalFiligreeCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                l10n.upcomingEvents,
                                style: TextStyle(
                                  color: AppColors.textMain(context),
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (countdown.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryMaroon
                                        .withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    countdown,
                                    style: const TextStyle(
                                      color: AppColors.primaryMaroon,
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
                              color: AppColors.backgroundWarm,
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
      ),
    );
  }
}

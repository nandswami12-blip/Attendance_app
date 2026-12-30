import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/app_magic.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../ai/presentation/mandal_ai_sheet.dart';
import '../../chat/data/chat_providers.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import 'widgets/birthday_and_notice_widgets.dart';

class MainAdminDashboardScreen extends ConsumerStatefulWidget {
  const MainAdminDashboardScreen({super.key});

  @override
  ConsumerState<MainAdminDashboardScreen> createState() =>
      _MainAdminDashboardScreenState();
}

class _MainAdminDashboardScreenState
    extends ConsumerState<MainAdminDashboardScreen> {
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
    ref.invalidate(membersStreamProvider);
    ref.invalidate(eventsStreamProvider);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final members = (ref.watch(membersStreamProvider).valueOrNull ?? [])
        .where((m) => m.vibhag == activeVibhag)
        .toList();
    final events = (ref.watch(eventsStreamProvider).valueOrNull ?? [])
        .where((e) => e.vibhag == activeVibhag)
        .toList();

    final activeCount = members.where((m) => m.isActive).length;

    final upcomingEvents = events
        .where((e) => e.status == EventStatus.planned)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final nextEvent = upcomingEvents.isNotEmpty ? upcomingEvents.first : null;
    final countdown = nextEvent != null
        ? _countdownLabel(nextEvent.date, isGu: l10n.localeName == 'gu')
        : '';

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        backgroundColor: AppColors.canvasBg(context),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            RoyalDrawerHeader(
              name: user?.name ?? l10n.roleMainAdmin,
              roleLabel: l10n.roleMainAdmin,
              logo: const MandalLogo(size: 58, showBorder: false),
            ),
            const SizedBox(height: 10),
            RoyalDrawerTile(
              icon: Icons.play_circle_outline,
              title: l10n.localeName == 'gu' ? 'વિડિઓઝ' : 'Videos',
              onTap: () {
                Navigator.pop(context);
                context.push('/videos');
              },
            ),
            RoyalDrawerTile(
              icon: Icons.account_balance_wallet_outlined,
              title: l10n.localeName == 'gu'
                  ? 'મંડળ હિસાબ ડાયરી'
                  : 'Mandal Hisab Diary',
              onTap: () {
                Navigator.pop(context);
                context.push('/admin/hisab');
              },
            ),
            RoyalDrawerTile(
              icon: Icons.auto_stories_rounded,
              title: l10n.localeName == 'gu'
                  ? 'નિયમ / સત્સંગ ડાયરી'
                  : 'Niyam / Satsang Diary',
              onTap: () {
                Navigator.pop(context);
                context.push('/niyam-diary');
              },
            ),
            RoyalDrawerTile(
              icon: Icons.settings_outlined,
              title: l10n.settings,
              onTap: () {
                Navigator.pop(context);
                context.push('/settings');
              },
            ),
            RoyalDrawerTile(
              icon: Icons.lock_outline,
              title: l10n.changePassword,
              onTap: () {
                Navigator.pop(context);
                context.push('/change-password');
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
            // Top Royal Temple Jharokha Curved Header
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
                GoldMedallionIconButton(
                  icon: Icons.forum_outlined,
                  tooltip: l10n.chatInboxTitle,
                  badgeCount: ref.watch(totalUnreadChatCountProvider),
                  onPressed: () => context.push('/chat'),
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
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                    child: GoldOrnamentDivider(
                      label: '"${l10n.jaySwaminarayan.replaceAll('|', '').trim()}"',
                    ),
                  ),
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: VibhagSwitcherPill(),
                    ),
                  ),

                  Builder(
                    builder: (context) {
                      final convs =
                          ref.watch(chatInboxConversationsProvider).valueOrNull ??
                              const [];
                      final unreadA = convs
                          .where((c) => (c.memberVibhag ?? 'A') == 'A')
                          .fold<int>(0, (s, c) => s + c.adminUnreadCount);
                      final unreadB = convs
                          .where((c) => c.memberVibhag == 'B')
                          .fold<int>(0, (s, c) => s + c.adminUnreadCount);
                      if (unreadA == 0 && unreadB == 0) {
                        return const SizedBox.shrink();
                      }
                      final isGu = l10n.localeName == 'gu';
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Row(
                          children: [
                            if (unreadA > 0)
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => context.push('/chat?vibhag=A'),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryMaroon,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: AppColors.goldBright),
                                    ),
                                    child: Text(
                                      isGu
                                          ? '💬 વિભાગ A ચેટ ($unreadA)'
                                          : '💬 Vibhag A ($unreadA)',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppColors.goldLight,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (unreadA > 0 && unreadB > 0)
                              const SizedBox(width: 8),
                            if (unreadB > 0)
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => context.push('/chat?vibhag=B'),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryMaroon,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: AppColors.goldBright),
                                    ),
                                    child: Text(
                                      isGu
                                          ? '💬 વિભાગ B ચેટ ($unreadB)'
                                          : '💬 Vibhag B ($unreadB)',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppColors.goldLight,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),

                  // Apple Clean Luxury Smart Hero Card
                  MagicEntrance(
                    index: 0,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Magic3DTiltCard(
                        borderRadius: 22,
                        maxTilt: 0.045,
                        child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg(context),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: AppColors.cardBorder(context),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: AppColors.isDark(context) ? 0.28 : 0.045,
                            ),
                            offset: const Offset(0, 6),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          QuantumNeuralOrb3D(
                            size: 52,
                            onTap: () => showMandalAiSheet(
                              context,
                              isGu: l10n.localeName == 'gu',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: SupabaseConfig.isConfigured
                                          ? StreamBuilder<
                                              List<Map<String, dynamic>>>(
                                              stream: resilientRealtimeStream(
                                                () => Supabase.instance.client
                                                    .from('users')
                                                    .stream(primaryKey: ['id'])
                                                    .eq('role', 'co_admin'),
                                                restFallback: () async {
                                                  final rows =
                                                      await SupabaseConfig
                                                          .runWithAuthRetry(
                                                    () => Supabase
                                                        .instance.client
                                                        .from('users')
                                                        .select()
                                                        .eq('role', 'co_admin'),
                                                  );
                                                  return List<
                                                      Map<String,
                                                          dynamic>>.from(
                                                      rows as List);
                                                },
                                              ),
                                              builder: (context, snap) {
                                                final coCount =
                                                    (snap.data ?? []).length;
                                                return Wrap(
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment
                                                          .center,
                                                  children: [
                                                    AnimatedCounterText(
                                                      value: activeCount,
                                                      prefix:
                                                          '${l10n.activeMembers}: ',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            AppColors.textMain(
                                                                context),
                                                      ),
                                                    ),
                                                    Text(
                                                      ' • ',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            AppColors.textMuted(
                                                                context),
                                                      ),
                                                    ),
                                                    AnimatedCounterText(
                                                      value: coCount,
                                                      prefix:
                                                          '${l10n.totalCoAdmins}: ',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            AppColors.textMain(
                                                                context),
                                                      ),
                                                    ),
                                                  ],
                                                );
                                              },
                                            )
                                          : AnimatedCounterText(
                                              value: activeCount,
                                              prefix:
                                                  '${l10n.activeMembers}: ',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    AppColors.textMain(context),
                                              ),
                                            ),
                                    ),
                                    InkWell(
                                      onTap: () => showMandalAiSheet(
                                        context,
                                        isGu: l10n.localeName == 'gu',
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: AppColors.goldMetallicGradient,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: AppColors.goldDeep,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: const Text(
                                          'AI',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primaryDarkMaroon,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (nextEvent != null) ...[
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton(
                                      onPressed: () => context.push(
                                        '/events/${nextEvent.id}/attendance',
                                        extra: nextEvent,
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            AppColors.primaryMaroon,
                                        foregroundColor: AppColors.goldLight,
                                        elevation: 2,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          side: const BorderSide(
                                            color: AppColors.goldBright,
                                            width: 1.2,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            l10n.takeAttendance,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 17,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                  ),
                  ),

                  const MagicEntrance(
                    index: 1,
                    child: DailyNoticeCard(canEdit: true),
                  ),
                  TodayBirthdaysCard(
                    activeMembers: members.where((m) => m.isActive).toList(),
                  ),
                  TomorrowBirthdaysCard(
                    activeMembers: members.where((m) => m.isActive).toList(),
                  ),
                  MonthlyBirthdaysQuickCard(
                    activeMembers: members.where((m) => m.isActive).toList(),
                  ),

                  // Responsive Gold-Bordered Royal Action Grid
                  // Featured Bento Row: Members & Events (Sample D/E)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _BentoFeatureCard(
                            icon: Icons.groups_rounded,
                            title: l10n.members,
                            subtitle: '$activeCount ${l10n.activeMembers}',
                            accent: AppColors.royalSapphire,
                            onTap: () => context.push('/members'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _BentoFeatureCard(
                            icon: Icons.calendar_month_rounded,
                            title: l10n.events,
                            subtitle: nextEvent != null
                                ? '${nextEvent.date} • ${nextEvent.time}'
                                : l10n.noUpcomingEvents,
                            accent: AppColors.royalEmerald,
                            onTap: () => context.push('/events'),
                          ),
                        ),
                      ],
                    ),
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
                      children: [
                        ActionGridTile(
                          icon: Icons.event_available_outlined,
                          label: l10n.attendance,
                          color: AppColors.secondarySaffron,
                          onTap: () => context.push('/attendance'),
                        ),
                        ActionGridTile(
                          icon: Icons.analytics_outlined,
                          label: l10n.attendanceDashboard,
                          color: AppColors.royalSapphire,
                          onTap: () => context.push('/attendance-dashboard'),
                        ),
                        ActionGridTile(
                          icon: Icons.bar_chart_rounded,
                          label: l10n.reports,
                          color: AppColors.peacockTeal,
                          onTap: () => context.push('/reports'),
                        ),
                        ActionGridTile(
                          icon: Icons.admin_panel_settings_outlined,
                          label: l10n.totalCoAdmins,
                          color: AppColors.velvetBurgundy,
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
                          color: AppColors.goldDeep,
                          onTap: () => context.push('/admin/backup'),
                        ),
                      ],
                    ),
                  ),

                  // Second Featured Bento Row: Gallery & Seva Roster (silk-ivory horizontal cards)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: _BentoFeatureCard(
                            icon: Icons.photo_library_rounded,
                            title: l10n.localeName == 'gu' ? 'ગેલેરી' : 'Gallery',
                            subtitle: '',
                            accent: AppColors.goldDeep,
                            isIvoryStyle: true,
                            onTap: () => context.push('/gallery'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _BentoFeatureCard(
                            icon: Icons.volunteer_activism_rounded,
                            title: l10n.localeName == 'gu'
                                ? 'સેવા વ્યવસ્થા'
                                : 'Seva Roster',
                            subtitle: '',
                            accent: AppColors.goldDeep,
                            isIvoryStyle: true,
                            onTap: () => context.push('/seva'),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Upcoming Events Clean Apple Card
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
                          RoyalFiligreeCard(
                            borderRadius: 14,
                            cornerLength: 12,
                            child: ListTile(
                              leading: Icon(
                                Icons.calendar_today_outlined,
                                color: AppColors.isDark(context)
                                    ? AppColors.goldLight
                                    : AppColors.primaryMaroon,
                              ),
                              title: nextEvent != null
                                  ? TranslatedText(
                                      nextEvent.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    )
                                  : Text(
                                      l10n.noUpcomingEvents,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                              subtitle: nextEvent != null
                                  ? Text(
                                      '${nextEvent.date} • ${nextEvent.time}')
                                  : null,
                              trailing: nextEvent != null
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: l10n.localeName == 'gu'
                                              ? 'સભ્ય QR સ્કેન કરો'
                                              : 'Scan Member QR',
                                          icon: const Icon(
                                            Icons.qr_code_scanner_rounded,
                                            color: AppColors.primaryMaroon,
                                            size: 21,
                                          ),
                                          onPressed: () => context.push(
                                            '/events/${nextEvent.id}/attendance',
                                            extra: nextEvent,
                                          ),
                                        ),
                                        TextButton(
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
                                        ),
                                      ],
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
      ),
    );
  }
}

class _BentoFeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final bool isIvoryStyle;
  final VoidCallback onTap;

  const _BentoFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    this.isIvoryStyle = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          gradient: dark
              ? null
              : isIvoryStyle
                  ? const LinearGradient(
                      colors: [Color(0xFFFFFFFF), Color(0xFFFFF6E3)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : LinearGradient(
                      colors: [
                        accent,
                        Color.lerp(accent, Colors.black, 0.28) ?? accent,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
          color: dark ? AppColors.darkCard : null,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: dark
                ? AppColors.cardBorder(context)
                : (isIvoryStyle ? AppColors.goldBorder : AppColors.goldBright),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: (dark
                      ? Colors.black
                      : (isIvoryStyle ? AppColors.goldDeep : accent))
                  .withValues(alpha: 0.22),
              offset: const Offset(0, 5),
              blurRadius: 14,
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    accent.withValues(alpha: 0.85),
                    accent,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: AppColors.goldBright, width: 1.4),
              ),
              child: Icon(
                icon,
                color: AppColors.goldLight,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isIvoryStyle ? 13.5 : 12,
                      fontWeight:
                          isIvoryStyle ? FontWeight.w700 : FontWeight.w600,
                      color: dark
                          ? AppColors.textMain(context)
                          : (isIvoryStyle
                              ? AppColors.primaryMaroon
                              : AppColors.goldLight),
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: dark
                            ? AppColors.textMain(context)
                            : Colors.white,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

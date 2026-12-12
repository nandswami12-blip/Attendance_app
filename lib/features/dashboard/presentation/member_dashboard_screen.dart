import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/data/communication_repository.dart';
import '../../communication/domain/communication_models.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../gallery/presentation/gallery_screen.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';

class MemberDashboardScreen extends ConsumerStatefulWidget {
  const MemberDashboardScreen({super.key});

  @override
  ConsumerState<MemberDashboardScreen> createState() =>
      _MemberDashboardScreenState();
}

class _MemberDashboardScreenState extends ConsumerState<MemberDashboardScreen> {
  int _selectedIndex = 0;

  Future<void> _confirmLogout(AppLocalizations l10n) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.logoutConfirmTitle),
        content: Text(l10n.logoutConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(96, 42)),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(authRepositoryProvider).signOut();
      ref.read(currentAppUserProvider.notifier).clear();
      if (mounted) context.go('/login');
    }
  }

  void _showAboutMandal(AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.appTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MandalLogo(size: 84),
            const SizedBox(height: 12),
            Text(
              l10n.jaySwaminarayan,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primaryMaroon,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
  }

  Future<void> _onRefresh(String? memberId) async {
    ref.invalidate(eventsStreamProvider);
    ref.invalidate(membersStreamProvider);
    if (memberId != null && memberId.isNotEmpty) {
      ref.invalidate(memberAttendanceHistoryProvider(memberId));
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final allEvents = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final plannedEvents =
        allEvents.where((e) => e.status == EventStatus.planned).toList();
    final nextEvent = plannedEvents.isNotEmpty ? plannedEvents.first : null;
    final countdown = nextEvent != null ? _countdownLabel(nextEvent.date) : '';

    final memberRecords = (user?.memberId != null && user!.memberId!.isNotEmpty)
        ? (ref.watch(memberAttendanceHistoryProvider(user.memberId!)).valueOrNull ??
            <AttendanceRecord>[])
        : <AttendanceRecord>[];
    final presentCnt =
        memberRecords.where((r) => r.status == AttendanceStatus.present).length;
    final attPct = memberRecords.isEmpty
        ? 0
        : ((presentCnt / memberRecords.length) * 100).round();

    final pages = [
      // Tab 0: Home (matching exact 2nd reference photo)
      Column(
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
                      onPressed: () => context.push('/settings'),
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
              onRefresh: () => _onRefresh(user?.memberId),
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
                      child: Text(
                        '${l10n.yourAttendance}: $attPct%  •  ${l10n.roleMember}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryMaroon,
                        ),
                      ),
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
                      children: [
                        ActionGridTile(
                          icon: Icons.fact_check_outlined,
                          label: l10n.myAttendance,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/my-attendance'),
                        ),
                        ActionGridTile(
                          icon: Icons.event_note_outlined,
                          label: l10n.upcomingEvents,
                          color: AppColors.primaryMaroon,
                          onTap: () => setState(() => _selectedIndex = 1),
                        ),
                        ActionGridTile(
                          icon: Icons.photo_library_outlined,
                          label: 'Gallery',
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/gallery'),
                        ),
                        ActionGridTile(
                          icon: Icons.play_circle_outline,
                          label: 'Videos',
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/videos'),
                        ),
                        ActionGridTile(
                          icon: Icons.person_outline,
                          label: l10n.myProfile,
                          color: AppColors.primaryMaroon,
                          onTap: () => setState(() => _selectedIndex = 3),
                        ),
                        ActionGridTile(
                          icon: Icons.info_outline,
                          label: l10n.aboutMandal,
                          color: AppColors.primaryMaroon,
                          onTap: () => _showAboutMandal(l10n),
                        ),
                      ],
                    ),
                  ),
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
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => setState(() => _selectedIndex = 1),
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

      // Tab 1: Upcoming Events
      Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.upcomingEvents,
            actions: const [LanguageTogglePill(lightOnDark: true)],
          ),
          Expanded(
            child: plannedEvents.isEmpty
                ? EmptyStateView(
                    icon: Icons.event_busy_outlined,
                    message: l10n.noUpcomingEvents,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: plannedEvents.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final ev = plannedEvents[i];
                      const thumbs = [
                        'assets/images/banner_1.jpg',
                        'assets/images/banner_2.jpg',
                        'assets/images/splash_screen.jpg',
                      ];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.asset(
                                  thumbs[i % thumbs.length],
                                  width: 106,
                                  height: 86,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ev.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.calendar_today_outlined,
                                          size: 13,
                                          color: AppColors.primaryMaroon,
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            '${ev.date} • ${ev.time}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      ev.venue,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),

      // Tab 2: Gallery (matching reference bottom bar)
      const GalleryScreen(showBackButton: false),

      // Tab 3: My Profile (exact 5th reference photo layout)
      Builder(
        builder: (context) {
          final members = ref.watch(membersStreamProvider).valueOrNull ?? [];
          Member? memberProfile;
          if (user?.memberId != null) {
            for (final m in members) {
              if (m.id == user!.memberId) {
                memberProfile = m;
                break;
              }
            }
          }
          final photoUrl = memberProfile?.photoUrl;
          final memberNo = memberProfile?.memberNumber;
          final address = memberProfile?.address;

          return Column(
            children: [
              CurvedMaroonHeader(
                title: l10n.myProfile,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.settings_outlined, color: Colors.white),
                    onPressed: () => context.push('/settings'),
                  ),
                ],
                bottomContent: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.spa_outlined,
                          color: AppColors.accentGold.withValues(alpha: 0.85),
                          size: 24,
                        ),
                        const SizedBox(width: 14),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.accentGold,
                              width: 2.5,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 42,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.16),
                            foregroundColor: Colors.white,
                            backgroundImage:
                                (photoUrl != null && photoUrl.isNotEmpty)
                                    ? NetworkImage(photoUrl)
                                    : null,
                            child: (photoUrl == null || photoUrl.isEmpty)
                                ? const Icon(Icons.person, size: 42)
                                : null,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Icon(
                          Icons.spa_outlined,
                          color: AppColors.accentGold.withValues(alpha: 0.85),
                          size: 24,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      user?.name ?? '',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      memberNo != null
                          ? '${l10n.memberNumberLabel} : $memberNo'
                          : l10n.roleMember,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.accentGold,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.phone_outlined,
                                color: AppColors.primaryMaroon),
                            title: Text(user?.mobileNumber ?? ''),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.email_outlined,
                                color: AppColors.primaryMaroon),
                            title: Text(user?.email ?? ''),
                          ),
                          if (address != null && address.trim().isNotEmpty) ...[
                            const Divider(height: 1),
                            ListTile(
                              leading: const Icon(Icons.location_on_outlined,
                                  color: AppColors.primaryMaroon),
                              title: Text(address),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.lock_outline,
                                color: AppColors.primaryMaroon),
                            title: Text(l10n.changePassword),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/change-password'),
                          ),
                          if (user?.memberId != null &&
                              user!.memberId!.isNotEmpty) ...[
                            const Divider(height: 1),
                            Consumer(
                              builder: (context, ref, _) {
                                final consent = ref
                                    .watch(memberConsentStreamProvider(
                                        user.memberId!))
                                    .valueOrNull;
                                final hasConsented =
                                    consent?.hasConsented ?? false;
                                return SwitchListTile(
                                  secondary: Icon(
                                    hasConsented
                                        ? Icons.check_circle
                                        : Icons.chat_outlined,
                                    color: hasConsented
                                        ? AppColors.successGreen
                                        : AppColors.textSecondary,
                                  ),
                                  title: Text(l10n.whatsappConsent),
                                  subtitle: Text(
                                    hasConsented
                                        ? l10n.consentGranted
                                        : l10n.consentNotGranted,
                                  ),
                                  value: hasConsented,
                                  onChanged: (val) {
                                    ref
                                        .read(communicationRepositoryProvider)
                                        .updateConsent(
                                          memberId: user.memberId!,
                                          hasConsented: val,
                                          method: val
                                              ? ConsentMethod.app
                                              : ConsentMethod.withdrawn,
                                        );
                                  },
                                );
                              },
                            ),
                          ],
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.fact_check_outlined,
                                color: AppColors.primaryMaroon),
                            title: Text(l10n.myAttendance),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/my-attendance'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.info_outline,
                                color: AppColors.primaryMaroon),
                            title: Text(l10n.aboutMandal),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _showAboutMandal(l10n),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton.icon(
                      onPressed: () => _confirmLogout(l10n),
                      icon: const Icon(Icons.logout),
                      label: Text(l10n.logout),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ];

    return Scaffold(
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l10n.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.event_outlined),
            selectedIcon: const Icon(Icons.event),
            label: l10n.events,
          ),
          NavigationDestination(
            icon: const Icon(Icons.photo_library_outlined),
            selectedIcon: const Icon(Icons.photo_library),
            label: 'Gallery',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: l10n.myProfile,
          ),
        ],
      ),
    );
  }
}

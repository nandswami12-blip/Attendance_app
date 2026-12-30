import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_magic.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/photo_crop_rotate_dialog.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/data/chat_repository.dart';
import '../../communication/data/communication_repository.dart';
import '../../communication/domain/communication_models.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../gallery/presentation/gallery_screen.dart';
import '../../members/data/member_repository.dart';
import '../../niyam/presentation/niyam_diary_screen.dart';
import '../../notifications/data/notification_service.dart';
import '../../reports/presentation/widgets/attendance_insights_widgets.dart';
import '../../members/domain/member_model.dart';
import '../../members/presentation/widgets/member_id_card_dialog.dart';
import 'widgets/birthday_and_notice_widgets.dart';

class MemberDashboardScreen extends ConsumerStatefulWidget {
  const MemberDashboardScreen({super.key});

  @override
  ConsumerState<MemberDashboardScreen> createState() =>
      _MemberDashboardScreenState();
}

class _MemberDashboardScreenState extends ConsumerState<MemberDashboardScreen> {
  int _selectedIndex = 0;

  bool _reminder1hBusy = false;

  Future<void> _showMemberSuggestionBox(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final controller = TextEditingController();
    final categories = isGu
        ? ['સુઝાવ', 'મદદ / પ્રશ્ન', 'ટેકનિકલ સમસ્યા']
        : ['Suggestion', 'Help / Question', 'Technical Issue'];
    String selectedCat = categories.first;
    bool sending = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                color: AppColors.primaryMaroon,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isGu ? 'સુઝાવ / હેલ્પ બોક્સ' : 'Suggestion / Help Box',
                  style: const TextStyle(fontSize: 17),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isGu
                      ? 'તમારો સુઝાવ અથવા પ્રશ્ન સીધો મુખ્ય એડમિન સુધી પહોંચશે.'
                      : 'Your suggestion or question goes directly to the Main Admin.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted(ctx),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: categories.map((cat) {
                    final selected = selectedCat == cat;
                    return ChoiceChip(
                      label: Text(cat, style: const TextStyle(fontSize: 12)),
                      selected: selected,
                      selectedColor:
                          AppColors.primaryMaroon.withValues(alpha: 0.18),
                      onSelected: sending
                          ? null
                          : (_) => setDialogState(() => selectedCat = cat),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLines: 4,
                  enabled: !sending,
                  decoration: InputDecoration(
                    hintText: isGu
                        ? 'અહીં તમારો સુઝાવ કે મદદની વિગત લખો...'
                        : 'Write your suggestion or question here...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
            ElevatedButton.icon(
              onPressed: sending
                  ? null
                  : () async {
                      final msgText = controller.text.trim();
                      if (msgText.isEmpty) return;
                      setDialogState(() => sending = true);
                      try {
                        final repo = ref.read(chatRepositoryProvider);
                        final convId = await repo.getOrCreateConversation(
                          channel: 'main_admin',
                        );
                        await repo.sendMessage(
                          conversationId: convId,
                          messageText: '[$selectedCat]\n$msgText',
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isGu
                                    ? 'તમારો સંદેશ મંડળ એડમિનને મોકલાઈ ગયો છે 🙏'
                                    : 'Sent to Mandal Admin 🙏',
                              ),
                              backgroundColor: AppColors.royalEmerald,
                            ),
                          );
                        }
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() => sending = false);
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppErrorFormatter.format(e, isGu: isGu),
                            ),
                            backgroundColor: AppColors.errorRed,
                          ),
                        );
                      }
                    },
              icon: const Icon(Icons.send_rounded, size: 17),
              label: Text(isGu ? 'મોકલો' : 'Send'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _changeOwnPhoto(
    AppLocalizations l10n,
    Member? memberProfile,
  ) async {
    final isGu = l10n.localeName == 'gu';
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.primaryMaroon),
              title: Text(isGu
                  ? 'ગેલેરીમાંથી ફોટો મૂકો (ચેટ + ID)'
                  : 'Choose Photo from Gallery'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await _uploadOwnPhoto(ImageSource.gallery, isGu);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined,
                  color: AppColors.primaryMaroon),
              title: Text(isGu
                  ? 'કેમેરાથી ફોટો લો'
                  : 'Take Photo with Camera'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await _uploadOwnPhoto(ImageSource.camera, isGu);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadOwnPhoto(ImageSource source, bool isGu) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 90,
      );
      if (picked == null) return;
      final rawBytes = await picked.readAsBytes();
      if (!mounted) return;
      final bytes = await ProfilePhotoProcessor.prepare(
        context,
        rawBytes,
        isGu: isGu,
      );
      if (bytes == null) return;
      await ref.read(chatRepositoryProvider).uploadAndSaveMemberChatPhoto(
            bytes: bytes,
            alsoUpdateIdPhoto: true,
          );
      ref.invalidate(membersStreamProvider);
      ref.invalidate(chatInboxConversationsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isGu
              ? 'તમારો ફેસ ફોટો અપડેટ થયો ✓'
              : 'Your face photo is updated ✓'),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.checkOnce(context);
    });
  }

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

  void _showMemberChatChoiceSheet(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final isGu = l10n.localeName == 'gu';
    final mainUnread = ref.read(myMainAdminUnreadCountProvider);
    final coAdmins =
        ref.read(vibhagCoAdminsProvider).valueOrNull ?? const [];
    final coConvs =
        ref.read(myCoAdminChatConversationsProvider).valueOrNull ?? const [];
    final coUnreadTotal = ref.read(myCoAdminUnreadCountProvider);

    int unreadForCoAdmin(String coId) {
      var sum = 0;
      for (final c in coConvs) {
        if (c.channel == 'co_admin:$coId') {
          sum += c.memberUnreadCount;
        }
      }
      return sum;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.backgroundWarm,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.goldBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isGu
                      ? 'કોની સાથે ચેટ કરવી છે?'
                      : 'Who would you like to chat with?',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryMaroon,
                  ),
                ),
                const SizedBox(height: 14),
                RoyalFiligreeCard(
                  cornerLength: 10,
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.primaryMaroon,
                      foregroundColor: AppColors.goldLight,
                      child: Icon(Icons.admin_panel_settings_outlined),
                    ),
                    title: Text(
                      isGu ? 'મુખ્ય એડમિન સાથે ચેટ' : 'Chat with Main Admin',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                    subtitle: Text(
                      isGu
                          ? 'ફક્ત મુખ્ય એડમિન (સહ-એડમિનને ન દેખાય)'
                          : 'Private to Main Admin (not visible to Co-Admin)',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: mainUnread > 0
                        ? CircleAvatar(
                            radius: 12,
                            backgroundColor: AppColors.primaryMaroon,
                            child: Text(
                              '$mainUnread',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.push('/my-chat?channel=main_admin');
                    },
                  ),
                ),
                const SizedBox(height: 10),
                if (coAdmins.isEmpty)
                  RoyalFiligreeCard(
                    cornerLength: 10,
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: AppColors.royalSapphire,
                        foregroundColor: Colors.white,
                        child: Icon(Icons.support_agent_rounded),
                      ),
                      title: Text(
                        isGu ? 'સહ-એડમિન સાથે ચેટ' : 'Chat with Co-Admin',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryMaroon,
                        ),
                      ),
                      subtitle: Text(
                        isGu
                            ? 'તમારા વિભાગના સહ-એડમિન સાથે અલગ ચેટ'
                            : 'Separate chat with your Vibhag Co-Admin',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: coUnreadTotal > 0
                          ? CircleAvatar(
                              radius: 12,
                              backgroundColor: AppColors.royalSapphire,
                              child: Text(
                                '$coUnreadTotal',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(ctx);
                        context.push('/my-chat?channel=co_admin');
                      },
                    ),
                  )
                else
                  ...coAdmins.map((ca) {
                    final coId = ca['id'] ?? '';
                    final coName = ca['name'] ?? 'Co-Admin';
                    final uCount = unreadForCoAdmin(coId);
                    final targetCh = 'co_admin:$coId';
                    final encodedTitle = Uri.encodeComponent(
                      isGu ? '$coName (સહ-એડમિન)' : '$coName (Co-Admin)',
                    );
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: RoyalFiligreeCard(
                        cornerLength: 10,
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.royalSapphire,
                            foregroundColor: Colors.white,
                            child: Icon(Icons.support_agent_rounded),
                          ),
                          title: Text(
                            coName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                          subtitle: Text(
                            isGu
                                ? 'સહ-એડમિન • ફક્ત તેમની સાથે ખાનગી ચેટ'
                                : 'Co-Admin • Private chat with them only',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: uCount > 0
                              ? CircleAvatar(
                                  radius: 12,
                                  backgroundColor: AppColors.royalSapphire,
                                  child: Text(
                                    '$uCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              : const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.pop(ctx);
                            context.push(
                              '/my-chat?channel=$targetCh&title=$encodedTitle',
                            );
                          },
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAboutMandal(AppLocalizations l10n) {
    showRoyalAboutMandalDialog(
      context,
      appTitle: l10n.appTitle,
      jaySwaminarayan: l10n.jaySwaminarayan,
      isGu: l10n.localeName == 'gu',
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final allEvents = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final plannedEvents =
        allEvents.where((e) => e.status == EventStatus.planned).toList();
    final nextEvent = plannedEvents.isNotEmpty ? plannedEvents.first : null;
    final countdown = nextEvent != null
        ? _countdownLabel(nextEvent.date, isGu: l10n.localeName == 'gu')
        : '';

    final memberRecords = (user?.memberId != null && user!.memberId!.isNotEmpty)
        ? (ref.watch(memberAttendanceHistoryProvider(user.memberId!)).valueOrNull ??
            <AttendanceRecord>[])
        : <AttendanceRecord>[];
    final myMembersList = ref.watch(membersStreamProvider).valueOrNull ?? [];
    final myMember = (user?.memberId != null && myMembersList.isNotEmpty)
        ? myMembersList.cast<Member?>().firstWhere(
              (m) => m?.id == user!.memberId,
              orElse: () => myMembersList.first,
            )
        : null;
    final presentCnt =
        memberRecords.where((r) => r.status == AttendanceStatus.present).length;
    final attPct = memberRecords.isEmpty
        ? 0
        : ((presentCnt / memberRecords.length) * 100).round();

    final pages = [
      // Tab 0: Home
      Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.appTitle,
            leading: GoldMedallionIconButton(
              icon: Icons.menu_rounded,
              onPressed: () => context.push('/settings'),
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
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AppColors.goldBright,
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.goldDeep.withValues(alpha: 0.25),
                            offset: const Offset(0, 3),
                            blurRadius: 6,
                          ),
                        ],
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
                              child: TranslatedText(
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
                  if (myMember != null && isBirthdayToday(myMember.dateOfBirth))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              AppColors.primaryMaroon,
                              AppColors.primaryDarkMaroon,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.accentGold,
                            width: 1.3,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.cake,
                              color: AppColors.accentGold,
                              size: 26,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TranslatedText(
                                l10n.localeName == 'gu'
                                    ? 'જય સ્વામિનારાયણ ${myMember.fullName}! જન્મદિવસની હાર્દિક શુભેચ્છાઓ 🎂'
                                    : 'Jay Swaminarayan ${myMember.fullName}! Happy Birthday from Nand Kishor Mandal 🎂',
                                isPersonName: true,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const DailyNoticeCard(canEdit: false),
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
                          icon: Icons.qr_code_scanner_rounded,
                          label: l10n.localeName == 'gu'
                              ? 'QR સ્કેન હાજરી'
                              : 'Scan QR',
                          color: AppColors.royalEmerald,
                          onTap: () => context.push('/scan-attendance'),
                        ),
                        ActionGridTile(
                          icon: Icons.fact_check_outlined,
                          label: l10n.myAttendance,
                          color: AppColors.primaryMaroon,
                          onTap: () => context.push('/my-attendance'),
                        ),
                        ActionGridTile(
                          icon: Icons.event_note_outlined,
                          label: l10n.upcomingEvents,
                          color: AppColors.secondarySaffron,
                          onTap: () => setState(() => _selectedIndex = 1),
                        ),
                        ActionGridTile(
                          icon: Icons.photo_library_outlined,
                          label: l10n.localeName == 'gu' ? 'ગેલેરી' : 'Gallery',
                          color: AppColors.lotusPink,
                          onTap: () => context.push('/gallery'),
                        ),
                        ActionGridTile(
                          icon: Icons.play_circle_outline,
                          label: l10n.localeName == 'gu' ? 'વિડિઓઝ' : 'Videos',
                          color: AppColors.royalSapphire,
                          onTap: () => context.push('/videos'),
                        ),
                        ActionGridTile(
                          icon: Icons.person_outline,
                          label: l10n.myProfile,
                          color: AppColors.peacockTeal,
                          onTap: () => setState(() => _selectedIndex = 3),
                        ),
                        ActionGridTile(
                          icon: Icons.chat_bubble_outline,
                          label: ref.watch(totalUnreadChatCountProvider) > 0
                              ? '${l10n.chatWithMandal} (${ref.watch(totalUnreadChatCountProvider)})'
                              : l10n.chatWithMandal,
                          color: AppColors.primaryMaroon,
                          onTap: () => _showMemberChatChoiceSheet(context, l10n),
                        ),
                        if (myMember != null)
                          ActionGridTile(
                            icon: Icons.qr_code_2,
                            label: l10n.localeName == 'gu'
                                ? 'ડિજિટલ ID'
                                : 'ID Card',
                            color: AppColors.goldDeep,
                            onTap: () =>
                                showMemberIdCardDialog(context, myMember),
                          ),
                        ActionGridTile(
                          icon: Icons.volunteer_activism_outlined,
                          label: l10n.localeName == 'gu'
                              ? 'સેવા વ્યવસ્થા'
                              : 'Seva Roster',
                          color: AppColors.royalEmerald,
                          onTap: () => context.push('/seva'),
                        ),
                        ActionGridTile(
                          icon: Icons.emoji_events_outlined,
                          label: l10n.localeName == 'gu'
                              ? 'ટૉપ-10 સભ્યો'
                              : 'Top 10',
                          color: AppColors.accentGold,
                          onTap: () => showTopLeaderboardSheet(
                            context,
                            vibhag: myMember?.vibhag ?? 'A',
                            isGu: l10n.localeName == 'gu',
                          ),
                        ),
                        ActionGridTile(
                          icon: Icons.auto_stories_rounded,
                          label: l10n.localeName == 'gu'
                              ? 'નિયમ ડાયરી'
                              : 'Niyam Diary',
                          color: AppColors.royalEmerald,
                          onTap: () => context.push('/niyam-diary'),
                        ),
                        ActionGridTile(
                          icon: Icons.lightbulb_outline_rounded,
                          label: l10n.localeName == 'gu'
                              ? 'સુઝાવ / મદદ'
                              : 'Suggestion',
                          color: AppColors.goldDeep,
                          onTap: () => _showMemberSuggestionBox(context, l10n),
                        ),
                        ActionGridTile(
                          icon: Icons.info_outline,
                          label: l10n.aboutMandal,
                          color: AppColors.velvetBurgundy,
                          onTap: () => _showAboutMandal(l10n),
                        ),
                      ],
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
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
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
                          const SizedBox(height: 8),
                          FutureBuilder<bool>(
                            future: LocalNotificationHelper.isOneHourReminderEnabled(),
                            builder: (ctx, snap) {
                              final enabled = snap.data ?? true;
                              final isGu = l10n.localeName == 'gu';
                              return Row(
                                children: [
                                  Icon(
                                    enabled
                                        ? Icons.notifications_active_rounded
                                        : Icons.notifications_off_outlined,
                                    size: 18,
                                    color: enabled
                                        ? AppColors.royalEmerald
                                        : AppColors.textMuted(ctx),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      isGu
                                          ? 'સભા પહેલાં ૧ કલાક ઓટો રિમાઇન્ડર'
                                          : '1-hr before auto event reminder',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textMain(ctx),
                                      ),
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: enabled,
                                    activeTrackColor: AppColors.royalEmerald,
                                    onChanged: _reminder1hBusy
                                        ? null
                                        : (val) async {
                                            setState(
                                                () => _reminder1hBusy = true);
                                            await LocalNotificationHelper
                                                .setOneHourReminderEnabled(
                                              val,
                                              allEvents,
                                            );
                                            if (mounted) {
                                              setState(() =>
                                                  _reminder1hBusy = false);
                                            }
                                          },
                                  ),
                                ],
                              );
                            },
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
            leading: GoldMedallionIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => setState(() => _selectedIndex = 0),
            ),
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
                      return Animated3DEntrance(
                        index: i,
                        child: RoyalFiligreeCard(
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
                                    const SizedBox(height: 8),
                                    _MemberEventRsvpBar(
                                      eventId: ev.id,
                                      memberId: myMember?.id ?? '',
                                      isGu: l10n.localeName == 'gu',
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
          final photoUrl =
              memberProfile?.displayChatPhotoUrl ?? memberProfile?.displayPhotoUrl;
          final memberNo = memberProfile?.memberNumber;
          final address = memberProfile?.address;

          return Column(
            children: [
              CurvedMaroonHeader(
                title: l10n.myProfile,
                leading: GoldMedallionIconButton(
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => setState(() => _selectedIndex = 0),
                ),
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
                        GestureDetector(
                          onTap: () => _changeOwnPhoto(l10n, memberProfile),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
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
                                  child: (photoUrl != null && photoUrl.isNotEmpty)
                                      ? ClipOval(
                                          child: Image.network(
                                            photoUrl,
                                            width: 84,
                                            height: 84,
                                            fit: BoxFit.cover,
                                            alignment: const Alignment(0, -0.78),
                                            errorBuilder: (_, __, ___) =>
                                                const Icon(Icons.person, size: 42),
                                          ),
                                        )
                                      : const Icon(Icons.person, size: 42),
                                ),
                              ),
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentGold,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.primaryMaroon,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    size: 13,
                                    color: AppColors.primaryDarkMaroon,
                                  ),
                                ),
                              ),
                            ],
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
                    Embossed3DText(
                      user?.name ?? '',
                      fontSize: 20.5,
                      isGold: true,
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
                            leading: const Icon(Icons.auto_stories_rounded,
                                color: AppColors.royalEmerald),
                            title: Text(
                              l10n.localeName == 'gu'
                                  ? 'નિયમ / સત્સંગ ડાયરી'
                                  : 'Niyam / Satsang Diary',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/niyam-diary'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.lightbulb_outline_rounded,
                                color: AppColors.goldDeep),
                            title: Text(
                              l10n.localeName == 'gu'
                                  ? 'સુઝાવ / હેલ્પ બોક્સ'
                                  : 'Suggestion / Help Box',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                _showMemberSuggestionBox(context, l10n),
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
                    const SizedBox(height: 16),
                    _MemberBadgesCard(
                      memberId: user?.memberId ?? user?.uid ?? 'guest',
                      records: memberRecords,
                      attPct: attPct,
                      presentCount: presentCnt,
                      isGu: l10n.localeName == 'gu',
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

    return MagicConfettiOverlay(
      trigger: myMember != null && isBirthdayToday(myMember.dateOfBirth),
      child: PopScope(
        canPop: _selectedIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _selectedIndex != 0) {
            setState(() => _selectedIndex = 0);
          }
        },
        child: Scaffold(
          body: RoyalBackgroundCanvas(child: pages[_selectedIndex]),
        ),
      ),
    );
  }
}

class _MemberEventRsvpBar extends StatefulWidget {
  final String eventId;
  final String memberId;
  final bool isGu;

  const _MemberEventRsvpBar({
    required this.eventId,
    required this.memberId,
    required this.isGu,
  });

  @override
  State<_MemberEventRsvpBar> createState() => _MemberEventRsvpBarState();
}

class _MemberEventRsvpBarState extends State<_MemberEventRsvpBar> {
  String? _status;
  String? _reason;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      Map<String, dynamic>? row;
      try {
        row = await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client
              .from('event_rsvps')
              .select('status, reason')
              .eq('event_id', widget.eventId)
              .eq('member_id', widget.memberId)
              .maybeSingle(),
        );
      } catch (_) {
        row = await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client
              .from('event_rsvps')
              .select('status')
              .eq('event_id', widget.eventId)
              .eq('member_id', widget.memberId)
              .maybeSingle(),
        );
      }
      if (mounted && row != null) {
        setState(() {
          _status = row?['status']?.toString();
          _reason = row?['reason']?.toString();
        });
      }
    } catch (_) {}
  }

  Future<void> _promptLeaveReason() async {
    final isGu = widget.isGu;
    final quickReasons = isGu
        ? ['બહારગામ', 'પરીક્ષા / અભ્યાસ', 'કામ / નોકરી', 'બીમારી']
        : ['Out of town', 'Exam / Study', 'Work / Job', 'Unwell'];
    final ctrl = TextEditingController(text: _reason ?? '');
    String? chosen = _reason;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isGu ? 'રજાનું કારણ જણાવો' : 'Leave Reason',
            style: const TextStyle(fontSize: 17),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isGu
                      ? 'એડમિનને ખબર પડે તે માટે કારણ પસંદ કરો અથવા લખો (વૈકલ્પિક):'
                      : 'Select or type a reason for Admins (optional):',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted(ctx),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: quickReasons.map((r) {
                    return ChoiceChip(
                      label: Text(r, style: const TextStyle(fontSize: 12)),
                      selected: chosen == r,
                      onSelected: (_) {
                        setDialogState(() {
                          chosen = r;
                          ctrl.text = r;
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: isGu
                        ? 'કારણ લખો (દા.ત. બહારગામ)...'
                        : 'Enter reason...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) => chosen = v,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isGu ? 'રદ કરો' : 'Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isGu ? 'સાચવો' : 'Save'),
            ),
          ],
        ),
      ),
    );

    final finalReason = ctrl.text.trim();
    ctrl.dispose();
    if (confirmed == true) {
      await _vote('no', reason: finalReason.isEmpty ? null : finalReason);
    }
  }

  Future<void> _vote(String status, {String? reason}) async {
    if (_saving || !SupabaseConfig.isConfigured) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _saving = true;
      _status = status;
      _reason = status == 'yes' ? null : reason;
    });
    try {
      try {
        await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client.rpc(
            'upsert_event_rsvp',
            params: {
              'p_event_id': widget.eventId,
              'p_status': status,
              'p_reason': status == 'yes' ? null : reason,
            },
          ),
        );
      } catch (_) {
        await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client.rpc(
            'upsert_event_rsvp',
            params: {
              'p_event_id': widget.eventId,
              'p_status': status,
            },
          ),
        );
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.isGu ? 'આવવાના છો?' : 'Attending?',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryMaroon,
                ),
              ),
            ),
            ChoiceChip(
              label: Text(
                widget.isGu ? 'હા ✓' : 'Yes ✓',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: _status == 'yes' ? Colors.white : AppColors.successGreen,
                ),
              ),
              selected: _status == 'yes',
              selectedColor: AppColors.successGreen,
              visualDensity: VisualDensity.compact,
              onSelected: _saving ? null : (_) => _vote('yes'),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: Text(
                widget.isGu ? 'ના ✗' : 'No ✗',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: _status == 'no' ? Colors.white : AppColors.errorRed,
                ),
              ),
              selected: _status == 'no',
              selectedColor: AppColors.errorRed,
              visualDensity: VisualDensity.compact,
              onSelected: _saving ? null : (_) => _promptLeaveReason(),
            ),
          ],
        ),
        if (_status == 'no' && (_reason ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.isGu ? 'રજા કારણ: $_reason' : 'Reason: $_reason',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _MemberBadgesCard extends StatelessWidget {
  final String memberId;
  final List<AttendanceRecord> records;
  final int attPct;
  final int presentCount;
  final bool isGu;

  const _MemberBadgesCard({
    required this.memberId,
    required this.records,
    required this.attPct,
    required this.presentCount,
    required this.isGu,
  });

  int _longestPresentStreak() {
    var best = 0;
    var cur = 0;
    for (final r in records) {
      if (r.status == AttendanceStatus.present) {
        cur++;
        if (cur > best) best = cur;
      } else {
        cur = 0;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final attStreak = _longestPresentStreak();
    return FutureBuilder<int>(
      future: NiyamDiaryScreen.getStreakDays(memberId),
      builder: (ctx, snap) {
        final niyamStreak = snap.data ?? 0;
        final badges = <({String title, IconData icon, bool unlocked, Color color})>[
          (
            title: isGu ? 'પ્રથમ પગલું' : 'First Step',
            icon: Icons.flag_rounded,
            unlocked: presentCount >= 1,
            color: AppColors.royalEmerald,
          ),
          (
            title: isGu ? 'સતત ૫ સભા' : '5x Streak',
            icon: Icons.local_fire_department_rounded,
            unlocked: attStreak >= 5,
            color: AppColors.primaryMaroon,
          ),
          (
            title: isGu ? 'નિયમિત રત્ન (80%+)' : 'Regular (80%+)',
            icon: Icons.workspace_premium_rounded,
            unlocked: attPct >= 80 && records.length >= 3,
            color: AppColors.goldDeep,
          ),
          (
            title: isGu ? '૧૦૦% હાજર' : '100% Perfect',
            icon: Icons.emoji_events_rounded,
            unlocked: attPct == 100 && records.length >= 3,
            color: AppColors.accentGold,
          ),
          (
            title: isGu ? 'નિયમ નિષ્ઠા (3+ દિવસ)' : 'Niyam (3+ days)',
            icon: Icons.auto_stories_rounded,
            unlocked: niyamStreak >= 3,
            color: Colors.deepPurple,
          ),
        ];

        return RoyalFiligreeCard(
          borderRadius: 18,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.military_tech_rounded,
                    color: AppColors.goldDeep,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isGu ? 'મારા નિયમિતતા બેજ' : 'My Consistency Badges',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMain(ctx),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: badges.map((b) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: b.unlocked
                          ? b.color.withValues(alpha: 0.14)
                          : AppColors.cardBorder(ctx).withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: b.unlocked
                            ? b.color.withValues(alpha: 0.6)
                            : AppColors.cardBorder(ctx),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          b.unlocked ? b.icon : Icons.lock_outline_rounded,
                          size: 15,
                          color: b.unlocked
                              ? b.color
                              : AppColors.textMuted(ctx),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          b.title,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: b.unlocked
                                ? AppColors.textMain(ctx)
                                : AppColors.textMuted(ctx),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }
}

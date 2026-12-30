import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_providers.dart';
import '../../communication/data/communication_repository.dart';
import '../../reports/data/member_progress_report_service.dart';
import '../data/member_repository.dart';
import '../domain/member_model.dart';
import 'widgets/member_id_card_dialog.dart';

enum _MemberFilter { active, inactive, noApp, noPhoto, all }

enum _MemberSort { numberAsc, numberDesc, nameAsc }

class MembersListScreen extends ConsumerStatefulWidget {
  const MembersListScreen({super.key});

  @override
  ConsumerState<MembersListScreen> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends ConsumerState<MembersListScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  _MemberFilter _filter = _MemberFilter.active;
  _MemberSort _sort = _MemberSort.numberAsc;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmResetAllPasswords(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isGu
              ? 'બધા સભ્યોનો પાસવર્ડ રીસેટ કરો?'
              : 'Reset All Member Passwords?',
        ),
        content: Text(
          isGu
              ? 'બધા સક્રિય સભ્યોનો પાસવર્ડ તેમના મોબાઈલ નંબરના છેલ્લા 6 અંક સેટ થઈ જશે અને લોગિન સિંક થશે. (મુખ્ય એડમિનનો પાસવર્ડ નહીં બદલાય).'
              : 'Sets all active members’ password to the last 6 digits of their mobile number and syncs their login accounts. (Main Admin password is unchanged).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 40)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      final res = await ref
          .read(memberRepositoryProvider)
          .resetAllMembersPasswordToMobileLast6();
      final updated = res['updatedCount'] ?? 0;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? '$updated સભ્યોનો પાસવર્ડ મોબાઈલના છેલ્લા 6 અંક સેટ થઈ ગયો!'
                : 'Updated $updated member passwords to mobile last 6 digits!',
          ),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _confirmAndCall(
    BuildContext context,
    AppLocalizations l10n,
    Member member,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.confirmCallTitle),
        content: Text(
          '${l10n.confirmCallMessage}\n${member.fullName}\n${member.mobileNumber}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            icon: const Icon(Icons.call, size: 18),
            label: Text(l10n.callMember),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(memberRepositoryProvider).openDialer(member.mobileNumber);
    }
  }

  bool _isBirthdayUpcoming(String? dob) {
    final raw = dob?.trim() ?? '';
    if (raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var nextBday = DateTime(now.year, parsed.month, parsed.day);
    if (nextBday.isBefore(today)) {
      nextBday = DateTime(now.year + 1, parsed.month, parsed.day);
    }
    final diff = nextBday.difference(today).inDays;
    return diff >= 0 && diff <= 7;
  }

  Future<void> _openMemberChat(Member m) async {
    try {
      final cid = await ref
          .read(chatRepositoryProvider)
          .getOrCreateConversation(memberId: m.id);
      if (!mounted) return;
      context.push(
        '/chat/conversation/$cid',
        extra: {
          'title': '${m.memberNumber}. ${m.fullName}',
          'subtitle': m.mobileNumber,
          'memberId': m.id,
        },
      );
    } catch (_) {}
  }

  Future<void> _shareMembersList(
    List<Member> members,
    String activeVibhag,
    bool isGu,
  ) async {
    if (members.isEmpty) return;
    final buf = StringBuffer()
      ..writeln('🙏 *જય સ્વામિનારાયણ* 🙏')
      ..writeln(
        isGu
            ? '📋 *નંદ કિશોર મંડળ લોયાધામ — સભ્ય યાદી (વિભાગ $activeVibhag)* (${members.length})'
            : '📋 *Nand Kishor Mandal Loyadham — Members (Vibhag $activeVibhag)* (${members.length})',
      )
      ..writeln('');
    for (final m in members) {
      buf.writeln('#${m.memberNumber} • *${m.fullName}* — ${m.mobileNumber}');
    }
    await Share.share(buf.toString().trim());
  }

  List<Member> _applyFilterAndSort(List<Member> input, String activeVibhag) {
    final isMainAdmin =
        ref.read(currentAppUserProvider).valueOrNull?.isMainAdmin == true;
    var list = input.where((m) {
      if (m.vibhag != activeVibhag) return false;
      if (!isMainAdmin && !m.isActive) return false;
      if (_filter == _MemberFilter.active && !m.isActive) return false;
      if (_filter == _MemberFilter.inactive && m.isActive) return false;
      if (_filter == _MemberFilter.noApp && (!m.isActive || m.appInstalled)) {
        return false;
      }
      if (_filter == _MemberFilter.noPhoto &&
          (!m.isActive || m.displayChatPhotoUrl != null)) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchesName = m.fullName.toLowerCase().contains(q);
        final matchesNumber = m.memberNumber.toString().contains(q);
        final matchesMobile = m.mobileNumber.contains(q);
        if (!matchesName && !matchesNumber && !matchesMobile) return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case _MemberSort.numberAsc:
        list.sort((a, b) => a.memberNumber.compareTo(b.memberNumber));
      case _MemberSort.numberDesc:
        list.sort((a, b) => b.memberNumber.compareTo(a.memberNumber));
      case _MemberSort.nameAsc:
        list.sort(
          (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
        );
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final membersAsync = ref.watch(membersStreamProvider);
    final consents = ref.watch(allConsentsStreamProvider).valueOrNull ?? {};
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final canAdd = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canAddMember ?? false);

    final isMainAdmin = currentUser?.isMainAdmin == true;
    final allList = (membersAsync.valueOrNull ?? [])
        .where((m) => m.vibhag == activeVibhag && (isMainAdmin || m.isActive))
        .toList();
    final activeCount = allList.where((m) => m.isActive).length;
    final inactiveCount = allList.length - activeCount;
    final installedCount = allList.where((m) => m.appInstalled).length;
    final noAppCount =
        allList.where((m) => m.isActive && !m.appInstalled).length;
    final noPhotoCount = allList
        .where((m) => m.isActive && m.displayChatPhotoUrl == null)
        .length;

    return Scaffold(
      floatingActionButton: canAdd
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/members/add'),
              backgroundColor: AppColors.primaryMaroon,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add),
              label: Text(l10n.addMember),
            )
          : null,
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: l10n.members,
            actions: [
              if (currentUser?.isMainAdmin == true)
                IconButton(
                  icon: const Icon(Icons.how_to_reg_rounded, color: Colors.white),
                  tooltip: l10n.localeName == 'gu'
                      ? 'નવા સભ્ય વિનંતીઓ'
                      : 'Registration Requests',
                  onPressed: () =>
                      _showRegistrationRequestsSheet(context, ref, l10n),
                ),
              if (currentUser?.isMainAdmin == true)
                IconButton(
                  icon: const Icon(Icons.key_outlined, color: Colors.white),
                  tooltip: l10n.localeName == 'gu'
                      ? 'બધા સભ્યોનો પાસવર્ડ = મોબાઈલના છેલ્લા 6 અંક'
                      : 'Sync All Member Passwords (Last 6 Digits)',
                  onPressed: () => _confirmResetAllPasswords(context, ref, l10n),
                ),
              if (canAdd)
                IconButton(
                  icon: const Icon(Icons.upload_file_outlined,
                      color: Colors.white),
                  tooltip: l10n.excelImport,
                  onPressed: () => context.push('/members/import'),
                ),
              IconButton(
                icon: const Icon(Icons.share_outlined, color: Colors.white),
                tooltip: l10n.localeName == 'gu'
                    ? 'સભ્ય યાદી શેર કરો'
                    : 'Share Member List',
                onPressed: () => _shareMembersList(
                  _applyFilterAndSort(allList, activeVibhag),
                  activeVibhag,
                  l10n.localeName == 'gu',
                ),
              ),
              PopupMenuButton<_MemberSort>(
                icon: const Icon(Icons.sort, color: Colors.white),
                initialValue: _sort,
                onSelected: (s) => setState(() => _sort = s),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _MemberSort.numberAsc,
                    child: Text(l10n.sortNumberAsc),
                  ),
                  PopupMenuItem(
                    value: _MemberSort.numberDesc,
                    child: Text(l10n.sortNumberDesc),
                  ),
                  PopupMenuItem(
                    value: _MemberSort.nameAsc,
                    child: Text(l10n.sortNameAsc),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: l10n.searchMembersHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                FilterChip(
                  label: Text('${l10n.statusActive} ($activeCount)'),
                  selected: _filter == _MemberFilter.active,
                  onSelected: (_) =>
                      setState(() => _filter = _MemberFilter.active),
                ),
                if (currentUser?.isMainAdmin == true) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text('${l10n.statusInactive} ($inactiveCount)'),
                    selected: _filter == _MemberFilter.inactive,
                    onSelected: (_) =>
                        setState(() => _filter = _MemberFilter.inactive),
                  ),
                ],
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(
                    l10n.localeName == 'gu'
                        ? 'એપ બાકી ($noAppCount)'
                        : 'No App ($noAppCount)',
                  ),
                  selected: _filter == _MemberFilter.noApp,
                  onSelected: (_) =>
                      setState(() => _filter = _MemberFilter.noApp),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(
                    l10n.localeName == 'gu'
                        ? 'ફોટો બાકી ($noPhotoCount)'
                        : 'No Photo ($noPhotoCount)',
                  ),
                  selected: _filter == _MemberFilter.noPhoto,
                  onSelected: (_) =>
                      setState(() => _filter = _MemberFilter.noPhoto),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text('${l10n.filterAll} (${allList.length})'),
                  selected: _filter == _MemberFilter.all,
                  onSelected: (_) => setState(() => _filter = _MemberFilter.all),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                const VibhagSwitcherPill(),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.royalIvoryCardGradient.first,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.goldBorder.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.smartphone_rounded,
                        size: 14,
                        color: AppColors.successGreen,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        l10n.localeName == 'gu'
                            ? '$installedCount/${allList.length} એપ'
                            : '$installedCount/${allList.length} App',
                        style: RoyalFonts.body(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryMaroon,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: membersAsync.when(
              data: (allMembers) {
                final members = _applyFilterAndSort(allMembers, activeVibhag);
                if (members.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.people_outline,
                    message: l10n.noMembersFound,
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(membersStreamProvider);
                    ref.invalidate(allConsentsStreamProvider);
                    await Future<void>.delayed(const Duration(milliseconds: 500));
                  },
                  color: AppColors.primaryMaroon,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                    itemCount: members.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final m = members[index];
                      final hasConsent = consents[m.id]?.hasConsented ?? false;
                      return Animated3DEntrance(
                        index: index,
                        child: RoyalFiligreeCard(
                          glowColor: m.isActive
                              ? AppColors.accentGold
                              : AppColors.textSecondary,
                          cornerLength: 13,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            leading: GestureDetector(
                              onTap: () => showMemberIdCardDialog(context, m),
                              child: Container(
                                padding: const EdgeInsets.all(2.2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: AppColors.goldMetallicGradient,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.divyaTejHalo
                                          .withValues(alpha: 0.35),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: CircleAvatar(
                                  radius: 26,
                                  backgroundColor: m.isActive
                                      ? AppColors.primaryMaroon
                                      : AppColors.textSecondary,
                                  child: m.displayChatPhotoUrl != null
                                      ? ClipOval(
                                          child: Image.network(
                                            m.displayChatPhotoUrl!,
                                            width: 52,
                                            height: 52,
                                            fit: BoxFit.cover,
                                            alignment:
                                                const Alignment(0, -0.78),
                                            errorBuilder: (_, __, ___) => Text(
                                              '${m.memberNumber}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        )
                                      : Text(
                                          '${m.memberNumber}',
                                          style: const TextStyle(
                                            color: AppColors.goldLight,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                            title: TranslatedText(
                              m.fullName,
                              isPersonName: true,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: RoyalFonts.display(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textMain(context),
                                height: 1.2,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      color: (AppColors.isDark(context)
                                              ? AppColors.goldBright
                                              : AppColors.primaryMaroon)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '#${m.memberNumber}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.isDark(context)
                                            ? AppColors.goldLight
                                            : AppColors.primaryMaroon,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: Text(
                                      m.mobileNumber,
                                      overflow: TextOverflow.ellipsis,
                                      style: RoyalFonts.body(
                                        fontSize: 13,
                                        color: AppColors.textMuted(context),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 5),
                                    child: Tooltip(
                                      message: m.appInstalled
                                          ? (l10n.localeName == 'gu'
                                              ? 'ફોનમાં એપ ચાલુ છે'
                                              : 'App Installed & Logged In')
                                          : (m.isLoggedOut
                                              ? (l10n.localeName == 'gu'
                                                  ? 'એપ ઇન્સ્ટોલ હતી, હાલ લોગઆઉટ છે'
                                                  : 'Logged Out')
                                              : (m.isUninstalled
                                                  ? (l10n.localeName == 'gu'
                                                      ? 'એપ અનઇન્સ્ટોલ કરેલ છે'
                                                      : 'App Uninstalled')
                                                  : (l10n.localeName == 'gu'
                                                      ? 'એપ ઇન્સ્ટોલ નથી'
                                                      : 'App Not Installed'))),
                                      child: Icon(
                                        m.appInstalled
                                            ? Icons.smartphone_rounded
                                            : (m.isLoggedOut
                                                ? Icons.logout_rounded
                                                : Icons.mobile_off_outlined),
                                        size: 14,
                                        color: m.appInstalled
                                            ? AppColors.successGreen
                                            : (m.isLoggedOut
                                                ? AppColors.warningOrange
                                                : (m.isUninstalled
                                                    ? AppColors.errorRed
                                                    : AppColors.textSecondary
                                                        .withValues(
                                                            alpha: 0.55))),
                                      ),
                                    ),
                                  ),
                                  if (_isBirthdayUpcoming(m.dateOfBirth))
                                    const Padding(
                                      padding: EdgeInsets.only(left: 4),
                                      child: Text(
                                        '🎂',
                                        style: TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  if (hasConsent)
                                    const Padding(
                                      padding: EdgeInsets.only(left: 4),
                                      child: Icon(
                                        Icons.verified,
                                        size: 14,
                                        color: AppColors.successGreen,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.assessment_outlined,
                                    size: 19,
                                    color: AppColors.goldDeep,
                                  ),
                                  tooltip: l10n.localeName == 'gu'
                                      ? 'પ્રગતિ કાર્ડ (PDF / WA)'
                                      : 'Progress Card (PDF / WA)',
                                  onPressed: () => MemberProgressReportService
                                      .showProgressSheet(
                                    context,
                                    member: m,
                                    isGu: l10n.localeName == 'gu',
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.chat_outlined,
                                    size: 19,
                                    color: AppColors.isDark(context)
                                        ? AppColors.goldLight
                                        : AppColors.primaryMaroon,
                                  ),
                                  tooltip: l10n.localeName == 'gu'
                                      ? 'એપ ચેટ'
                                      : 'Chat',
                                  onPressed: () => _openMemberChat(m),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.call_outlined,
                                    color: AppColors.royalEmerald,
                                  ),
                                  tooltip: l10n.callMember,
                                  onPressed: () =>
                                      _confirmAndCall(context, l10n, m),
                                ),
                              ],
                            ),
                            onTap: () =>
                                context.push('/members/${m.id}', extra: m),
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
                actionLabel:
                    l10n.localeName == 'gu' ? 'ફરી પ્રયાસ કરો' : 'Retry',
                onAction: () => ref.invalidate(membersStreamProvider),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Future<void> _showRegistrationRequestsSheet(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    if (!SupabaseConfig.isConfigured) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollCtrl) => FutureBuilder<List<Map<String, dynamic>>>(
            future: SupabaseConfig.runWithAuthRetry(
              () async {
                final rows = await Supabase.instance.client
                    .from('member_registration_requests')
                    .select()
                    .eq('status', 'pending')
                    .order('created_at', ascending: false);
                return (rows as List<dynamic>)
                    .cast<Map<String, dynamic>>();
              },
            ),
            builder: (ctx, snap) {
              final items = snap.data ?? const [];
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.how_to_reg_rounded,
                          color: AppColors.primaryMaroon,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isGu
                                ? 'નવા સભ્ય રજિસ્ટ્રેશન વિનંતીઓ'
                                : 'Pending Member Requests',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textMain(ctx),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: snap.connectionState == ConnectionState.waiting
                          ? const Center(child: CircularProgressIndicator())
                          : snap.hasError
                              ? Center(
                                  child: Text(
                                    AppErrorFormatter.format(
                                      snap.error!,
                                      isGu: isGu,
                                    ),
                                  ),
                                )
                              : items.isEmpty
                                  ? Center(
                                      child: Text(
                                        isGu
                                            ? 'કોઈ બાકી વિનંતી નથી'
                                            : 'No pending requests',
                                        style: TextStyle(
                                          color: AppColors.textMuted(ctx),
                                        ),
                                      ),
                                    )
                                  : ListView.builder(
                                      controller: scrollCtrl,
                                      itemCount: items.length,
                                      itemBuilder: (_, idx) {
                                        final req = items[idx];
                                        final reqId = req['id'].toString();
                                        final name =
                                            (req['full_name'] ?? '').toString();
                                        final mobile =
                                            (req['mobile_number'] ?? '')
                                                .toString();
                                        final vibhag =
                                            (req['vibhag'] ?? 'A').toString();
                                        final addr =
                                            (req['address'] ?? '').toString();
                                        final dob =
                                            (req['date_of_birth'] ?? '')
                                                .toString();
                                        return Card(
                                          margin:
                                              const EdgeInsets.only(bottom: 10),
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '$name  (વિભાગ $vibhag)',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text('📱 $mobile'),
                                                if (addr.isNotEmpty)
                                                  Text('📍 $addr'),
                                                if (dob.isNotEmpty)
                                                  Text('🎂 $dob'),
                                                const SizedBox(height: 8),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.end,
                                                  children: [
                                                    TextButton(
                                                      onPressed: () async {
                                                        await Supabase
                                                            .instance.client
                                                            .from(
                                                                'member_registration_requests')
                                                            .update({
                                                          'status': 'rejected',
                                                          'reviewed_at':
                                                              DateTime.now()
                                                                  .toUtc()
                                                                  .toIso8601String(),
                                                        }).eq('id', reqId);
                                                        setSheet(() {});
                                                      },
                                                      child: Text(
                                                        isGu
                                                            ? 'રદ કરો'
                                                            : 'Reject',
                                                        style: const TextStyle(
                                                          color: AppColors
                                                              .errorRed,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    ElevatedButton.icon(
                                                      onPressed: () async {
                                                        try {
                                                          final cleanMobile =
                                                              mobile.replaceAll(
                                                                  RegExp(
                                                                      r'[^0-9]'),
                                                                  '');
                                                          final defaultPwd =
                                                              cleanMobile
                                                                          .length >=
                                                                      6
                                                                  ? cleanMobile
                                                                      .substring(
                                                                          cleanMobile.length -
                                                                              6)
                                                                  : cleanMobile;
                                                          await ref
                                                              .read(
                                                                  memberRepositoryProvider)
                                                              .createMember(
                                                                fullName: name,
                                                                mobileNumber:
                                                                    cleanMobile,
                                                                email:
                                                                    '$cleanMobile@loyadham.app',
                                                                initialPassword:
                                                                    defaultPwd,
                                                                address: addr,
                                                                dateOfBirth:
                                                                    dob,
                                                                vibhag: vibhag,
                                                              );
                                                          await Supabase
                                                              .instance.client
                                                              .from(
                                                                  'member_registration_requests')
                                                              .update({
                                                            'status':
                                                                'approved',
                                                            'reviewed_at':
                                                                DateTime.now()
                                                                    .toUtc()
                                                                    .toIso8601String(),
                                                          }).eq('id', reqId);
                                                          ref.invalidate(
                                                              membersStreamProvider);
                                                          setSheet(() {});
                                                          if (context.mounted) {
                                                            ScaffoldMessenger
                                                                    .of(context)
                                                                .showSnackBar(
                                                              SnackBar(
                                                                content: Text(
                                                                  isGu
                                                                      ? '$name મંજૂર થયા ✓ (પાસવર્ડ: $defaultPwd)'
                                                                      : '$name approved ✓ (Pwd: $defaultPwd)',
                                                                ),
                                                                backgroundColor:
                                                                    AppColors
                                                                        .royalEmerald,
                                                              ),
                                                            );
                                                          }
                                                        } catch (e) {
                                                          if (context.mounted) {
                                                            ScaffoldMessenger
                                                                    .of(context)
                                                                .showSnackBar(
                                                              SnackBar(
                                                                content: Text(
                                                                  AppErrorFormatter
                                                                      .format(
                                                                    e,
                                                                    isGu: isGu,
                                                                  ),
                                                                ),
                                                                backgroundColor:
                                                                    AppColors
                                                                        .errorRed,
                                                              ),
                                                            );
                                                          }
                                                        }
                                                      },
                                                      icon: const Icon(
                                                        Icons.check_rounded,
                                                        size: 16,
                                                      ),
                                                      label: Text(
                                                        isGu
                                                            ? 'મંજૂર કરો'
                                                            : 'Approve',
                                                      ),
                                                    ),
                                                  ],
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
              );
            },
          ),
        ),
      ),
    );
  }
}

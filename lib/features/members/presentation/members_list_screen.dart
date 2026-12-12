import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/data/communication_repository.dart';
import '../data/member_repository.dart';
import '../domain/member_model.dart';

enum _MemberFilter { active, inactive, all }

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

  List<Member> _applyFilterAndSort(List<Member> input) {
    var list = input.where((m) {
      if (_filter == _MemberFilter.active && !m.isActive) return false;
      if (_filter == _MemberFilter.inactive && m.isActive) return false;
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
    final canAdd = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canAddMember ?? false);

    final allList = membersAsync.valueOrNull ?? [];
    final activeCount = allList.where((m) => m.isActive).length;
    final inactiveCount = allList.length - activeCount;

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
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.members,
            actions: [
              if (canAdd)
                IconButton(
                  icon: const Icon(Icons.upload_file_outlined,
                      color: Colors.white),
                  tooltip: l10n.excelImport,
                  onPressed: () => context.push('/members/import'),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                FilterChip(
                  label: Text('${l10n.statusActive} ($activeCount)'),
                  selected: _filter == _MemberFilter.active,
                  onSelected: (_) =>
                      setState(() => _filter = _MemberFilter.active),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text('${l10n.statusInactive} ($inactiveCount)'),
                  selected: _filter == _MemberFilter.inactive,
                  onSelected: (_) =>
                      setState(() => _filter = _MemberFilter.inactive),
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
          Expanded(
            child: membersAsync.when(
              data: (allMembers) {
                final members = _applyFilterAndSort(allMembers);
                if (members.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.people_outline,
                    message: l10n.noMembersFound,
                    actionLabel: canAdd ? l10n.addMember : null,
                    onAction: canAdd ? () => context.push('/members/add') : null,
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
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: CircleAvatar(
                            radius: 24,
                            backgroundColor: m.isActive
                                ? AppColors.primaryMaroon
                                : AppColors.textSecondary,
                            backgroundImage:
                                (m.photoUrl != null && m.photoUrl!.isNotEmpty)
                                    ? NetworkImage(m.photoUrl!)
                                    : null,
                            child: (m.photoUrl == null || m.photoUrl!.isEmpty)
                                ? Text(
                                    '${m.memberNumber}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                          title: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.accentGold
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '#${m.memberNumber}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryDarkMaroon,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  m.fullName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (hasConsent)
                                const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: Icon(
                                    Icons.verified,
                                    size: 16,
                                    color: AppColors.successGreen,
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(m.mobileNumber),
                          ),
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.call_outlined,
                              color: AppColors.successGreen,
                            ),
                            tooltip: l10n.callMember,
                            onPressed: () => _confirmAndCall(context, l10n, m),
                          ),
                          onTap: () =>
                              context.push('/members/${m.id}', extra: m),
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
    );
  }
}

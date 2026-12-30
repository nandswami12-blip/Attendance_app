import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_magic.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../../reports/presentation/widgets/attendance_insights_widgets.dart';

/// Opens the practical, real-data Mandal Smart AI Assistant sheet.
Future<void> showMandalAiSheet(
  BuildContext context, {
  required bool isGu,
}) {
  HapticFeedback.mediumImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MandalAiSheet(isGu: isGu),
  );
}

class _MandalAiSheet extends ConsumerStatefulWidget {
  final bool isGu;

  const _MandalAiSheet({required this.isGu});

  @override
  ConsumerState<_MandalAiSheet> createState() => _MandalAiSheetState();
}

class _MandalAiSheetState extends ConsumerState<_MandalAiSheet> {
  final TextEditingController _queryCtrl = TextEditingController();
  bool _loadingStats = true;
  int _lastPresent = 0;
  int _lastTotal = 0;
  String _lastEventName = '';
  List<Member> _lastAbsentMembers = [];
  List<Member> _searchResults = [];
  String _generatedMessage = '';
  String _activeTab = 'insights'; // 'insights' | 'absent' | 'message'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRealInsights());
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRealInsights() async {
    if (!SupabaseConfig.isConfigured) {
      if (mounted) setState(() => _loadingStats = false);
      return;
    }
    try {
      final vibhag = ref.read(activeVibhagProvider);
      final members = (ref.read(membersStreamProvider).valueOrNull ?? [])
          .where((m) => m.vibhag == vibhag && m.isActive)
          .toList();
      final events = (ref.read(eventsStreamProvider).valueOrNull ?? [])
          .where((e) => e.vibhag == vibhag && e.status == EventStatus.completed)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      if (events.isEmpty) {
        if (mounted) setState(() => _loadingStats = false);
        return;
      }

      final latest = events.first;
      final rows = await SupabaseConfig.runWithAuthRetry(
        () => Supabase.instance.client
            .from('attendance')
            .select('member_id, status')
            .eq('event_id', latest.id),
      );
      final list = List<Map<String, dynamic>>.from(rows as List);
      final presentIds = <String>{};
      final absentIds = <String>{};
      for (final r in list) {
        final mid = (r['member_id'] ?? '').toString();
        final st = (r['status'] ?? '').toString();
        if (st == 'present') {
          presentIds.add(mid);
        } else if (st == 'absent') {
          absentIds.add(mid);
        }
      }
      final absentMembers =
          members.where((m) => absentIds.contains(m.id)).toList();

      if (mounted) {
        setState(() {
          _lastEventName = latest.name;
          _lastPresent = presentIds.length;
          _lastTotal = list.isNotEmpty ? list.length : members.length;
          _lastAbsentMembers = absentMembers;
          _loadingStats = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  void _onSearchChanged(String raw, List<Member> activeMembers) {
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    final matches = activeMembers.where((m) {
      return m.fullName.toLowerCase().contains(q) ||
          m.mobileNumber.contains(q) ||
          m.memberNumber.toString() == q;
    }).take(6).toList();
    setState(() => _searchResults = matches);
  }

  String _buildSabhaInvite({
    required String vibhag,
    required MandalEvent? nextEvent,
    required int expectedTurnout,
  }) {
    if (widget.isGu) {
      if (nextEvent != null) {
        return '🙏 જય સ્વામિનારાયણ!\n'
            '✨ નંદ કિશોર મંડળ લોયાધામ (વિભાગ $vibhag)\n\n'
            '📅 આગામી સભા: ${nextEvent.name}\n'
            '🗓 તારીખ: ${nextEvent.date}\n'
            '⏰ સમય: ${nextEvent.time}\n'
            '📍 સ્થળ: ${nextEvent.venue}\n\n'
            'બધા સભ્યોને સમયસર પધારવા હાર્દિક આમંત્રણ છે. એપમાં "હું આવીશ" વોટ જરૂર કરજો.';
      }
      return '🙏 જય સ્વામિનારાયણ!\n'
          '✨ નંદ કિશોર મંડળ લોયાધામ (વિભાગ $vibhag)\n'
          'છેલ્લી સભામાં $_lastPresent/$_lastTotal સભ્યો હાજર રહ્યા હતા (~$expectedTurnout અપેક્ષિત). બધા સભ્યોને નિયમિત સભામાં આવવા વિનંતી.';
    }
    if (nextEvent != null) {
      return '🙏 Jay Swaminarayan!\n'
          '📅 Upcoming Sabha: ${nextEvent.name}\n'
          '🗓 Date: ${nextEvent.date} • ⏰ ${nextEvent.time}\n'
          '📍 Venue: ${nextEvent.venue}\n'
          'Please RSVP in the app!';
    }
    return '🙏 Jay Swaminarayan! Last Sabha attendance was $_lastPresent/$_lastTotal. Please join regularly!';
  }

  Future<void> _callMember(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _whatsappMember(Member m) async {
    final digits = m.mobileNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final intl = digits.length == 10 ? '91$digits' : digits;
    final text = widget.isGu
        ? '🙏 જય સ્વામિનારાયણ ${m.fullName}! છેલ્લી સભામાં તમારી ગેરહાજરી હતી. આવતી સભામાં જરૂર પધારશો.'
        : '🙏 Jay Swaminarayan ${m.fullName}! We missed you at the last Sabha. Hope to see you at the next one!';
    final uri = Uri.parse(
      'https://wa.me/$intl?text=${Uri.encodeComponent(text)}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final isGu = widget.isGu;
    final vibhag = ref.watch(activeVibhagProvider);
    final allMembers = (ref.watch(membersStreamProvider).valueOrNull ?? [])
        .where((m) => m.vibhag == vibhag)
        .toList();
    final activeMembers = allMembers.where((m) => m.isActive).toList();
    final events = (ref.watch(eventsStreamProvider).valueOrNull ?? [])
        .where((e) => e.vibhag == vibhag && e.status == EventStatus.planned)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final nextEvent = events.isNotEmpty ? events.first : null;

    final lastPct =
        _lastTotal > 0 ? ((_lastPresent / _lastTotal) * 100).round() : 0;
    final expectedTurnout = _lastTotal > 0
        ? ((activeMembers.length * (lastPct / 100.0))).round()
        : (activeMembers.length * 0.78).round();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: AppColors.canvasBg(context),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: scrollCtrl,
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const QuantumNeuralOrb3D(size: 48),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isGu ? 'સ્માર્ટ મંડળ સહાયક' : 'Mandal Smart Assistant',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textMain(context),
                          ),
                        ),
                        Text(
                          isGu
                              ? 'વિભાગ $vibhag • અસલ હાજરી, ગેરહાજર ફોલો-અપ અને આમંત્રણ'
                              : 'Vibhag $vibhag • Live attendance, follow-up & invites',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _queryCtrl,
                onChanged: (v) => _onSearchChanged(v, activeMembers),
                decoration: InputDecoration(
                  hintText: isGu
                      ? 'સભ્યનું નામ, #નંબર અથવા મોબાઇલ લખીને તરત શોધો...'
                      : 'Search member name, #number or mobile...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primaryMaroon,
                  ),
                  suffixIcon: _queryCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _queryCtrl.clear();
                            _onSearchChanged('', activeMembers);
                          },
                        )
                      : null,
                ),
              ),
              if (_searchResults.isNotEmpty) ...[
                const SizedBox(height: 10),
                ..._searchResults.map(
                  (m) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        backgroundColor:
                            AppColors.primaryMaroon.withValues(alpha: 0.12),
                        child: Text(
                          '#${m.memberNumber}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryMaroon,
                          ),
                        ),
                      ),
                      title: TranslatedText(
                        m.fullName,
                        isPersonName: true,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(m.mobileNumber),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.call_rounded,
                              color: AppColors.royalEmerald,
                              size: 20,
                            ),
                            onPressed: () => _callMember(m.mobileNumber),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              color: AppColors.primaryMaroon,
                              size: 20,
                            ),
                            onPressed: () {
                              Navigator.pop(context);
                              context.push('/members/${m.id}', extra: m);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cardBg(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.cardBorder(context)),
                ),
                child: _loadingStats
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _lastEventName.isNotEmpty
                                      ? (isGu
                                          ? 'છેલ્લી સભા: $_lastEventName'
                                          : 'Last Sabha: $_lastEventName')
                                      : (isGu
                                          ? 'સક્રિય સભ્યો: ${activeMembers.length}'
                                          : 'Active Members: ${activeMembers.length}'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted(context),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _lastTotal > 0
                                      ? '$lastPct% (${isGu ? '$_lastPresent/$_lastTotal હાજર' : '$_lastPresent/$_lastTotal present'})'
                                      : '${activeMembers.length} ${isGu ? 'સભ્યો' : 'members'}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryMaroon,
                                  ),
                                ),
                                if (_lastTotal > 0)
                                  Text(
                                    isGu
                                        ? 'આગામી સભામાં અપેક્ષિત પ્રસાદ: ~$expectedTurnout+'
                                        : 'Estimated next Prasad/Seats: ~$expectedTurnout+',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted(context),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: () {
                              final msg = _buildSabhaInvite(
                                vibhag: vibhag,
                                nextEvent: nextEvent,
                                expectedTurnout: expectedTurnout,
                              );
                              setState(() {
                                _generatedMessage = msg;
                                _activeTab = 'message';
                              });
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primaryMaroon,
                              foregroundColor: AppColors.goldLight,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(isGu ? 'આમંત્રણ બનાવો' : 'Create Invite'),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(
                      isGu
                          ? '⚠️ છેલ્લે ગેરહાજર (${_lastAbsentMembers.length})'
                          : '⚠️ Last Absent (${_lastAbsentMembers.length})',
                    ),
                    selected: _activeTab == 'absent',
                    onSelected: (_) => setState(() => _activeTab = 'absent'),
                  ),
                  ActionChip(
                    label: Text(isGu ? '🏆 ટૉપ-10' : '🏆 Top-10'),
                    onPressed: () {
                      Navigator.pop(context);
                      showTopLeaderboardSheet(
                        context,
                        vibhag: vibhag,
                        isGu: isGu,
                      );
                    },
                  ),
                  ActionChip(
                    label: Text(isGu ? '📊 વિગતવાર ડેશબોર્ડ' : '📊 Full Dashboard'),
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/attendance-dashboard');
                    },
                  ),
                ],
              ),
              if (_activeTab == 'absent') ...[
                const SizedBox(height: 12),
                if (_lastAbsentMembers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      isGu
                          ? 'છેલ્લી સભામાં કોઈ ગેરહાજર નોંધાયું નથી!'
                          : 'No absent members recorded in last Sabha!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted(context)),
                    ),
                  )
                else
                  ..._lastAbsentMembers.map(
                    (m) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.errorRed.withValues(alpha: 0.12),
                          child: Text(
                            '#${m.memberNumber}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.errorRed,
                            ),
                          ),
                        ),
                        title: TranslatedText(
                          m.fullName,
                          isPersonName: true,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(m.mobileNumber),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: isGu ? 'કૉલ કરો' : 'Call',
                              icon: const Icon(
                                Icons.call_rounded,
                                color: AppColors.royalEmerald,
                                size: 20,
                              ),
                              onPressed: () => _callMember(m.mobileNumber),
                            ),
                            IconButton(
                              tooltip: 'WhatsApp',
                              icon: const Icon(
                                Icons.chat_rounded,
                                color: AppColors.primaryMaroon,
                                size: 20,
                              ),
                              onPressed: () => _whatsappMember(m),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              if (_activeTab == 'message' && _generatedMessage.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _generatedMessage,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: AppColors.textMain(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: _generatedMessage),
                                );
                                HapticFeedback.selectionClick();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isGu ? 'મેસેજ કોપી થયો' : 'Copied!',
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 17),
                              label: Text(isGu ? 'કોપી' : 'Copy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => Share.share(_generatedMessage),
                              icon: const Icon(Icons.share_rounded, size: 17),
                              label: Text(isGu ? 'શેર કરો' : 'Share'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_ui.dart';
import '../data/chat_providers.dart';
import '../data/chat_repository.dart';

class ChatDeliveryReportScreen extends ConsumerStatefulWidget {
  const ChatDeliveryReportScreen({super.key});

  @override
  ConsumerState<ChatDeliveryReportScreen> createState() =>
      _ChatDeliveryReportScreenState();
}

class _ChatDeliveryReportScreenState
    extends ConsumerState<ChatDeliveryReportScreen> {
  String _tab = 'broadcasts'; // 'broadcasts' | 'events'
  bool _loading = true;
  Object? _error;
  List<BroadcastDeliverySummary> _broadcasts = const [];
  List<EventDeliverySummary> _events = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(chatRepositoryProvider);
      final results = await Future.wait([
        repo.fetchBroadcastDeliveryReport(),
        repo.fetchEventChatDeliveryReport(),
      ]);
      if (!mounted) return;
      setState(() {
        _broadcasts = results[0] as List<BroadcastDeliverySummary>;
        _events = results[1] as List<EventDeliverySummary>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  String _fmt(DateTime? dt) {
    if (dt == null) return '—';
    return DateFormat('dd MMM • hh:mm a').format(dt.toLocal());
  }

  Future<void> _openRecipientsSheet({
    required String title,
    required Future<List<RecipientDeliveryStatus>> Function() loader,
    required bool isGu,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) => _RecipientBreakdownSheet(
          title: title,
          loader: loader,
          scrollController: scrollCtrl,
          isGu: isGu,
        ),
      ),
    );
  }

  Widget _statChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: isGu
                ? 'મેસેજ પહોંચ અને વાંચ્યા રિપોર્ટ'
                : 'Message Delivery & Read Report',
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white),
                onPressed: _loadData,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Center(
                      child: Text(
                        isGu
                            ? 'બ્રોડકાસ્ટ (${_broadcasts.length})'
                            : 'Broadcasts (${_broadcasts.length})',
                      ),
                    ),
                    selected: _tab == 'broadcasts',
                    onSelected: (_) => setState(() => _tab = 'broadcasts'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: Center(
                      child: Text(
                        isGu
                            ? 'કાર્યક્રમ ચેટ (${_events.length})'
                            : 'Event Alerts (${_events.length})',
                      ),
                    ),
                    selected: _tab == 'events',
                    onSelected: (_) => setState(() => _tab = 'events'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyStateView(
                        icon: Icons.error_outline,
                        message: 'Error: $_error',
                        actionLabel: isGu ? 'ફરી પ્રયાસ' : 'Retry',
                        onAction: _loadData,
                      )
                    : RefreshIndicator(
                        color: AppColors.primaryMaroon,
                        onRefresh: _loadData,
                        child: _tab == 'broadcasts'
                            ? _buildBroadcastList(isGu)
                            : _buildEventList(isGu),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildBroadcastList(bool isGu) {
    if (_broadcasts.isEmpty) {
      return EmptyStateView(
        icon: Icons.campaign_outlined,
        message: isGu ? 'હજુ કોઈ બ્રોડકાસ્ટ મોકલેલ નથી' : 'No broadcasts sent yet',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount: _broadcasts.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final b = _broadcasts[index];
        final displayTitle = b.title?.isNotEmpty == true
            ? b.title!
            : (isGu ? 'બ્રોડકાસ્ટ મેસેજ' : 'Broadcast Message');

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openRecipientsSheet(
              title: displayTitle,
              loader: () => ref
                  .read(chatRepositoryProvider)
                  .fetchBroadcastRecipientsStatus(b.broadcastId),
              isGu: isGu,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TranslatedText(
                          displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryMaroon,
                          ),
                        ),
                      ),
                      Text(
                        _fmt(b.createdAt),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TranslatedText(
                    b.messageText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _statChip(
                        icon: Icons.groups_outlined,
                        label: isGu
                            ? 'કુલ: ${b.totalCount}'
                            : 'Sent: ${b.totalCount}',
                        color: AppColors.primaryMaroon,
                      ),
                      _statChip(
                        icon: Icons.done_all,
                        label: isGu
                            ? 'પહોંચ્યા: ${b.deliveredCount}'
                            : 'Delivered: ${b.deliveredCount}',
                        color: AppColors.successGreen,
                      ),
                      _statChip(
                        icon: Icons.schedule,
                        label: isGu
                            ? 'બાકી: ${b.notDeliveredCount}'
                            : 'Pending: ${b.notDeliveredCount}',
                        color: AppColors.warningOrange,
                      ),
                      _statChip(
                        icon: Icons.visibility_outlined,
                        label: isGu
                            ? 'જોયા: ${b.readCount}'
                            : 'Seen: ${b.readCount}',
                        color: const Color(0xFF0284C7),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      isGu
                          ? 'સભ્યવાર યાદી જોવા ટચ કરો →'
                          : 'Tap for member-wise list →',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEventList(bool isGu) {
    if (_events.isEmpty) {
      return EmptyStateView(
        icon: Icons.event_note_outlined,
        message: isGu
            ? 'હજુ કોઈ કાર્યક્રમ ચેટ મેસેજ મોકલેલ નથી'
            : 'No event chat alerts sent yet',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount: _events.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final ev = _events[index];
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openRecipientsSheet(
              title: ev.eventName,
              loader: () => ref
                  .read(chatRepositoryProvider)
                  .fetchEventChatRecipientsStatus(ev.eventId),
              isGu: isGu,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TranslatedText(
                          ev.eventName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryMaroon,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceCream,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Text(
                          isGu ? 'વિભાગ ${ev.vibhag}' : 'Vibhag ${ev.vibhag}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ev.eventDate} • ${_fmt(ev.lastSentAt)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _statChip(
                        icon: Icons.groups_outlined,
                        label: isGu
                            ? 'કુલ: ${ev.totalCount}'
                            : 'Sent: ${ev.totalCount}',
                        color: AppColors.primaryMaroon,
                      ),
                      _statChip(
                        icon: Icons.done_all,
                        label: isGu
                            ? 'પહોંચ્યા: ${ev.deliveredCount}'
                            : 'Delivered: ${ev.deliveredCount}',
                        color: AppColors.successGreen,
                      ),
                      _statChip(
                        icon: Icons.schedule,
                        label: isGu
                            ? 'બાકી: ${ev.notDeliveredCount}'
                            : 'Pending: ${ev.notDeliveredCount}',
                        color: AppColors.warningOrange,
                      ),
                      _statChip(
                        icon: Icons.visibility_outlined,
                        label: isGu
                            ? 'જોયા: ${ev.readCount}'
                            : 'Seen: ${ev.readCount}',
                        color: const Color(0xFF0284C7),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      isGu
                          ? 'સભ્યવાર યાદી જોવા ટચ કરો →'
                          : 'Tap for member-wise list →',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RecipientBreakdownSheet extends StatefulWidget {
  final String title;
  final Future<List<RecipientDeliveryStatus>> Function() loader;
  final ScrollController scrollController;
  final bool isGu;

  const _RecipientBreakdownSheet({
    required this.title,
    required this.loader,
    required this.scrollController,
    required this.isGu,
  });

  @override
  State<_RecipientBreakdownSheet> createState() =>
      _RecipientBreakdownSheetState();
}

class _RecipientBreakdownSheetState extends State<_RecipientBreakdownSheet> {
  String _filter = 'all'; // 'all' | 'read' | 'delivered_only' | 'pending'
  bool _loading = true;
  Object? _error;
  List<RecipientDeliveryStatus> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await widget.loader();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  String _fmt(DateTime? dt) {
    if (dt == null) return '';
    return DateFormat('dd/MM hh:mm a').format(dt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final isGu = widget.isGu;
    final readList = _rows.where((r) => r.isRead).toList();
    final deliveredOnlyList =
        _rows.where((r) => r.isDelivered && !r.isRead).toList();
    final pendingList = _rows.where((r) => !r.isDelivered).toList();

    final visible = switch (_filter) {
      'read' => readList,
      'delivered_only' => deliveredOnlyList,
      'pending' => pendingList,
      _ => _rows,
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TranslatedText(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryMaroon,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              ChoiceChip(
                label: Text(
                  isGu ? 'બધા (${_rows.length})' : 'All (${_rows.length})',
                ),
                selected: _filter == 'all',
                onSelected: (_) => setState(() => _filter = 'all'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(
                  isGu
                      ? 'જોયા (${readList.length})'
                      : 'Seen (${readList.length})',
                ),
                selected: _filter == 'read',
                onSelected: (_) => setState(() => _filter = 'read'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(
                  isGu
                      ? 'ફક્ત પહોંચ્યા (${deliveredOnlyList.length})'
                      : 'Delivered (${deliveredOnlyList.length})',
                ),
                selected: _filter == 'delivered_only',
                onSelected: (_) => setState(() => _filter = 'delivered_only'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(
                  isGu
                      ? 'નથી પહોંચ્યા (${pendingList.length})'
                      : 'Pending (${pendingList.length})',
                ),
                selected: _filter == 'pending',
                onSelected: (_) => setState(() => _filter = 'pending'),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? EmptyStateView(
                      icon: Icons.error_outline,
                      message: AppErrorFormatter.format(_error!, isGu: isGu),
                    )
                  : visible.isEmpty
                      ? EmptyStateView(
                          icon: Icons.person_search_outlined,
                          message: isGu
                              ? 'આ વિભાગમાં કોઈ સભ્ય નથી'
                              : 'No members in this status',
                        )
                      : ListView.separated(
                          controller: widget.scrollController,
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                          itemCount: visible.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (_, idx) {
                            final r = visible[idx];
                            final Color statusColor;
                            final IconData statusIcon;
                            final String statusText;

                            if (r.isRead) {
                              statusColor = const Color(0xFF0284C7);
                              statusIcon = Icons.done_all;
                              statusText = isGu
                                  ? 'જોયું • ${_fmt(r.readAt)}'
                                  : 'Seen • ${_fmt(r.readAt)}';
                            } else if (r.isDelivered) {
                              statusColor = AppColors.successGreen;
                              statusIcon = Icons.done_all;
                              statusText = isGu
                                  ? 'પહોંચ્યું • ${_fmt(r.deliveredAt)}'
                                  : 'Delivered • ${_fmt(r.deliveredAt)}';
                            } else {
                              statusColor = AppColors.warningOrange;
                              statusIcon = Icons.done;
                              statusText = isGu
                                  ? 'હજુ પહોંચ્યું નથી'
                                  : 'Not delivered yet';
                            }

                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      statusColor.withValues(alpha: 0.14),
                                  foregroundColor: statusColor,
                                  child: Text(
                                    '${r.memberNumber}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: TranslatedText(
                                  r.fullName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${r.mobileNumber} • ${isGu ? 'વિભાગ' : 'Vibhag'} ${r.vibhag}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Icon(statusIcon,
                                            size: 14, color: statusColor),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            statusText,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: statusColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  context.push(
                                    '/chat/conversation/${r.conversationId}',
                                    extra: {
                                      'title':
                                          '${r.memberNumber}. ${r.fullName}',
                                    },
                                  );
                                },
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}

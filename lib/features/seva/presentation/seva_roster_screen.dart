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
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';

class SevaDuty {
  final String id;
  final String? eventId;
  final String title;
  final String sevaCategory;
  final String dutyDate;
  final String dutyTime;
  final String vibhag;
  final String? assignedMemberId;
  final String assignedMemberName;
  final String notes;
  final String status; // 'assigned' | 'completed'

  const SevaDuty({
    required this.id,
    this.eventId,
    required this.title,
    required this.sevaCategory,
    required this.dutyDate,
    required this.dutyTime,
    required this.vibhag,
    this.assignedMemberId,
    required this.assignedMemberName,
    required this.notes,
    required this.status,
  });

  bool get isCompleted => status == 'completed';

  factory SevaDuty.fromMap(Map<String, dynamic> map) {
    final rawVibhag = (map['vibhag'] as String? ?? 'A').toUpperCase();
    return SevaDuty(
      id: map['id'] as String? ?? '',
      eventId: map['event_id'] as String?,
      title: map['title'] as String? ?? '',
      sevaCategory: map['seva_category'] as String? ?? 'સભા વ્યવસ્થા',
      dutyDate: map['duty_date'] as String? ?? '',
      dutyTime: map['duty_time'] as String? ?? '',
      vibhag: rawVibhag == 'B' ? 'B' : 'A',
      assignedMemberId: map['assigned_member_id'] as String?,
      assignedMemberName: map['assigned_member_name'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
      status: map['status'] as String? ?? 'assigned',
    );
  }
}

class _SevaTemplate {
  final String emoji;
  final String titleGu;
  final String titleEn;
  final String category;

  const _SevaTemplate({
    required this.emoji,
    required this.titleGu,
    required this.titleEn,
    required this.category,
  });
}

final sevaDutiesStreamProvider = StreamProvider<List<SevaDuty>>((ref) {
  if (!SupabaseConfig.isConfigured) return Stream.value([]);
  final user = ref.watch(currentAppUserProvider).valueOrNull;
  if (user == null) return Stream.value([]);
  final client = Supabase.instance.client;
  return resilientRealtimeStream(
    () => client
        .from('seva_duties')
        .stream(primaryKey: ['id'])
        .order('duty_date', ascending: false)
        .map((rows) => rows.map(SevaDuty.fromMap).toList()),
    restFallback: () async {
      final rows = await SupabaseConfig.runWithAuthRetry(
        () => client
            .from('seva_duties')
            .select()
            .order('duty_date', ascending: false),
      );
      return (rows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(SevaDuty.fromMap)
          .toList();
    },
  );
});

class SevaRosterScreen extends ConsumerStatefulWidget {
  const SevaRosterScreen({super.key});

  @override
  ConsumerState<SevaRosterScreen> createState() => _SevaRosterScreenState();
}

class _SevaRosterScreenState extends ConsumerState<SevaRosterScreen> {
  String _statusFilter = 'all'; // 'all' | 'assigned' | 'completed'
  String _categoryFilter = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  static const _categories = <String>[
    'સભા વ્યવસ્થા',
    'પ્રસાદ સેવા',
    'સ્ટેજ / માઇક',
    'સ્વચ્છતા',
    'રજિસ્ટ્રેશન',
    'અન્ય',
  ];

  static const _quickTemplates = <_SevaTemplate>[
    _SevaTemplate(
      emoji: '🪑',
      titleGu: 'આસન-પાથરણા વ્યવસ્થા',
      titleEn: 'Hall Seating & Mats',
      category: 'સભા વ્યવસ્થા',
    ),
    _SevaTemplate(
      emoji: '🍬',
      titleGu: 'પ્રસાદ વિતરણ સેવા',
      titleEn: 'Prasad Distribution',
      category: 'પ્રસાદ સેવા',
    ),
    _SevaTemplate(
      emoji: '🎙️',
      titleGu: 'માઇક અને સાઉન્ડ સેવા',
      titleEn: 'Mic & Sound Setup',
      category: 'સ્ટેજ / માઇક',
    ),
    _SevaTemplate(
      emoji: '🧹',
      titleGu: 'સભા હોલ સ્વચ્છતા',
      titleEn: 'Hall Cleanliness',
      category: 'સ્વચ્છતા',
    ),
    _SevaTemplate(
      emoji: '👟',
      titleGu: 'જૂતા-ચંપલ સ્ટેન્ડ સેવા',
      titleEn: 'Footwear Stand Seva',
      category: 'સભા વ્યવસ્થા',
    ),
    _SevaTemplate(
      emoji: '💧',
      titleGu: 'પીવાના પાણીની સેવા',
      titleEn: 'Drinking Water Seva',
      category: 'પ્રસાદ સેવા',
    ),
    _SevaTemplate(
      emoji: '🪷',
      titleGu: 'આરતી / ઠાકોરજી થાળ',
      titleEn: 'Aarti & Thal Seva',
      category: 'સભા વ્યવસ્થા',
    ),
    _SevaTemplate(
      emoji: '📋',
      titleGu: 'હાજરી / રજિસ્ટ્રેશન ડેસ્ક',
      titleEn: 'Attendance / Registration',
      category: 'રજિસ્ટ્રેશન',
    ),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'પ્રસાદ સેવા':
        return Icons.bakery_dining_outlined;
      case 'સ્ટેજ / માઇક':
        return Icons.mic_none_rounded;
      case 'સ્વચ્છતા':
        return Icons.cleaning_services_outlined;
      case 'રજિસ્ટ્રેશન':
        return Icons.fact_check_outlined;
      case 'અન્ય':
        return Icons.handshake_outlined;
      case 'સભા વ્યવસ્થા':
      default:
        return Icons.volunteer_activism_outlined;
    }
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtTime(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final p = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$h:$m $p';
  }

  TimeOfDay _parseTimeOrDefault(String raw) {
    final match =
        RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false)
            .firstMatch(raw.trim());
    if (match == null) return const TimeOfDay(hour: 19, minute: 0);
    var hour = int.tryParse(match.group(1) ?? '') ?? 19;
    final min = int.tryParse(match.group(2) ?? '') ?? 0;
    final amPm = (match.group(3) ?? '').toUpperCase();
    if (amPm == 'PM' && hour < 12) hour += 12;
    if (amPm == 'AM' && hour == 12) hour = 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: min.clamp(0, 59));
  }

  Future<Member?> _pickMemberSheet(
    BuildContext context, {
    required List<Member> activeMembers,
    required Map<String, int> memberSevaCounts,
    required bool isGu,
    String? currentMemberId,
  }) async {
    final sorted = List<Member>.from(activeMembers)
      ..sort((a, b) {
        final ca = memberSevaCounts[a.id] ?? 0;
        final cb = memberSevaCounts[b.id] ?? 0;
        if (ca != cb) return ca.compareTo(cb);
        return a.memberNumber.compareTo(b.memberNumber);
      });

    var query = '';
    return showModalBottomSheet<Member?>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = sorted.where((m) {
            if (query.isEmpty) return true;
            final q = query.toLowerCase();
            return m.fullName.toLowerCase().contains(q) ||
                m.memberNumber.toString().contains(q) ||
                m.mobileNumber.contains(q);
          }).toList();

          final minCount = sorted.isEmpty
              ? 0
              : (memberSevaCounts[sorted.first.id] ?? 0);

          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            expand: false,
            builder: (_, scrollCtrl) => Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.people_alt_outlined,
                          color: AppColors.primaryMaroon),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isGu
                              ? 'સેવક પસંદ કરો (ઓછી સેવા મુજબ ક્રમ)'
                              : 'Select Sevak (Least Sevas First)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryMaroon,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    onChanged: (v) => setSheetState(() => query = v.trim()),
                    decoration: InputDecoration(
                      hintText: isGu
                          ? 'નામ, નંબર અથવા મોબાઈલ શોધો...'
                          : 'Search by name, number, or mobile...',
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final m = filtered[i];
                      final count = memberSevaCounts[m.id] ?? 0;
                      final isSuggested = count == minCount;
                      final isSelected = m.id == currentMemberId;
                      final avatarUrl = m.displayChatPhotoUrl;
                      return ListTile(
                        selected: isSelected,
                        selectedTileColor:
                            AppColors.accentGold.withValues(alpha: 0.14),
                        leading: CircleAvatar(
                          radius: 21,
                          backgroundColor: AppColors.primaryMaroon,
                          child: avatarUrl != null
                              ? ClipOval(
                                  child: Image.network(
                                    avatarUrl,
                                    width: 42,
                                    height: 42,
                                    fit: BoxFit.cover,
                                    alignment: const Alignment(0, -0.78),
                                    errorBuilder: (_, __, ___) => Text(
                                      '${m.memberNumber}',
                                      style: const TextStyle(
                                        color: AppColors.goldLight,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                              : Text(
                                  '${m.memberNumber}',
                                  style: const TextStyle(
                                    color: AppColors.goldLight,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        title: TranslatedText(
                          m.fullName,
                          prefix: '#${m.memberNumber} • ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          isGu
                              ? '${m.mobileNumber} • અત્યાર સુધી $count સેવા'
                              : '${m.mobileNumber} • $count seva(s)',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: isSuggested
                            ? StatusBadge(
                                label: isGu ? 'વારો' : 'Suggested',
                                color: AppColors.successGreen,
                              )
                            : Text(
                                '$count',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                        onTap: () => Navigator.of(ctx).pop(m),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openAssignOrEditDialog(
    BuildContext context, {
    required String activeVibhag,
    required List<Member> activeMembers,
    required List<MandalEvent> vibhagEvents,
    required Map<String, int> memberSevaCounts,
    required bool isGu,
    SevaDuty? existing,
    _SevaTemplate? preset,
  }) async {
    final isEdit = existing != null;
    final titleCtrl = TextEditingController(
      text: existing?.title ??
          (preset != null ? (isGu ? preset.titleGu : preset.titleEn) : ''),
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final formKey = GlobalKey<FormState>();

    var category = existing?.sevaCategory ??
        preset?.category ??
        _categories.first;
    if (!_categories.contains(category)) {
      category = _categories.last;
    }

    var selectedDate = (existing != null
            ? DateTime.tryParse(existing.dutyDate)
            : null) ??
        DateTime.now();
    var selectedTime = existing != null && existing.dutyTime.isNotEmpty
        ? _parseTimeOrDefault(existing.dutyTime)
        : const TimeOfDay(hour: 19, minute: 0);
    String? selectedMemberId = existing?.assignedMemberId;
    String? selectedEventId = existing?.eventId;
    var notifyMember = true;
    var isSaving = false;

    Member? findSelectedMember() {
      if (selectedMemberId == null) return null;
      for (final m in activeMembers) {
        if (m.id == selectedMemberId) return m;
      }
      return null;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final pickedMember = findSelectedMember();
          return AlertDialog(
            title: Text(
              isEdit
                  ? (isGu ? 'સેવામાં ફેરફાર કરો' : 'Edit / Reassign Seva')
                  : (isGu ? 'નવી સેવા સોંપો' : 'Assign Seva Duty'),
            ),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: isGu ? 'સેવાનું નામ' : 'Seva Title',
                        hintText: isGu
                            ? 'દા.ત. આસન વ્યવસ્થા / પાણી સેવા'
                            : 'e.g. Hall Seating / Prasad',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? (isGu ? 'નામ લખવું જરૂરી છે' : 'Title required')
                          : null,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      decoration: InputDecoration(
                        labelText: isGu ? 'સેવા પ્રકાર' : 'Seva Category',
                      ),
                      items: _categories
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => category = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    // Searchable Member Picker with Face Photo + Rotation Count
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final picked = await _pickMemberSheet(
                          ctx,
                          activeMembers: activeMembers,
                          memberSevaCounts: memberSevaCounts,
                          isGu: isGu,
                          currentMemberId: selectedMemberId,
                        );
                        if (picked != null) {
                          setDialogState(() => selectedMemberId = picked.id);
                        }
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText:
                              isGu ? 'સેવક (સભ્ય) પસંદ કરો' : 'Assign Sevak',
                          suffixIcon: selectedMemberId != null
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () => setDialogState(
                                    () => selectedMemberId = null,
                                  ),
                                )
                              : const Icon(Icons.arrow_drop_down),
                        ),
                        child: pickedMember != null
                            ? TranslatedText(
                                pickedMember.fullName,
                                isPersonName: true,
                                prefix: '#${pickedMember.memberNumber} ',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textMain(ctx),
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : Text(
                                isGu
                                    ? '-- વૈકલ્પિક (ટેપ કરી પસંદ કરો) --'
                                    : '-- Optional (Tap to choose) --',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textMuted(ctx),
                                ),
                              ),
                      ),
                    ),
                    if (vibhagEvents.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        initialValue: vibhagEvents.any((e) => e.id == selectedEventId)
                            ? selectedEventId
                            : null,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: isGu
                              ? 'કાર્યક્રમ સાથે જોડો'
                              : 'Link Event (Optional)',
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(isGu ? '-- કોઈ નહીં --' : '-- None --'),
                          ),
                          ...vibhagEvents.take(20).map(
                                (e) => DropdownMenuItem<String?>(
                                  value: e.id,
                                  child: Text(
                                    '${e.name} (${e.date})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                        ],
                        onChanged: (v) {
                          setDialogState(() {
                            selectedEventId = v;
                            if (v != null && !isEdit) {
                              for (final ev in vibhagEvents) {
                                if (ev.id == v) {
                                  final parsedDate = DateTime.tryParse(ev.date);
                                  if (parsedDate != null) {
                                    selectedDate = parsedDate;
                                  }
                                  if (ev.time.isNotEmpty) {
                                    selectedTime = _parseTimeOrDefault(ev.time);
                                  }
                                  break;
                                }
                              }
                            }
                          });
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: selectedDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2030),
                              );
                              if (picked != null) {
                                setDialogState(() => selectedDate = picked);
                              }
                            },
                            icon: const Icon(Icons.calendar_today, size: 15),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _fmtDate(selectedDate),
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: selectedTime,
                              );
                              if (picked != null) {
                                setDialogState(() => selectedTime = picked);
                              }
                            },
                            icon: const Icon(Icons.access_time, size: 15),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _fmtTime(selectedTime),
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: isGu ? 'નોંધ / સૂચના' : 'Notes',
                      ),
                    ),
                    if (selectedMemberId != null)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: notifyMember,
                        onChanged: (v) =>
                            setDialogState(() => notifyMember = v ?? true),
                        title: Text(
                          isGu
                              ? 'સભ્યને ચેટ + ફોન પર જાણ કરો'
                              : 'Notify member via chat & push',
                          style: const TextStyle(fontSize: 13.5),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          isSaving ? null : () => Navigator.of(ctx).pop(),
                      child: Text(isGu ? 'રદ કરો' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: isSaving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() => isSaving = true);
                        try {
                          final client = Supabase.instance.client;
                          final cleanTitle = titleCtrl.text.trim();
                          final dateStr = _fmtDate(selectedDate);
                          final timeStr = _fmtTime(selectedTime);
                          final memberName = pickedMember?.fullName ?? '';

                          if (isEdit) {
                            await SupabaseConfig.runWithAuthRetry(
                              () => client.from('seva_duties').update({
                                'title': cleanTitle,
                                'seva_category': category,
                                'duty_date': dateStr,
                                'duty_time': timeStr,
                                'event_id': selectedEventId,
                                'assigned_member_id': selectedMemberId,
                                'assigned_member_name': memberName,
                                'notes': notesCtrl.text.trim(),
                                'updated_at': DateTime.now().toIso8601String(),
                              }).eq('id', existing.id),
                            );

                            if (notifyMember && selectedMemberId != null) {
                              try {
                                await client.functions.invoke(
                                  'send-push-notification',
                                  body: {
                                    'kind': 'seva_duty',
                                    'title': cleanTitle,
                                    'date': dateStr,
                                    'time': timeStr,
                                    'vibhag': activeVibhag,
                                    'member_id': selectedMemberId,
                                  },
                                );
                              } catch (_) {}
                            }
                          } else {
                            await SupabaseConfig.runWithAuthRetry(
                              () => client.rpc(
                                'assign_seva_duty',
                                params: {
                                  'p_title': cleanTitle,
                                  'p_category': category,
                                  'p_date': dateStr,
                                  'p_time': timeStr,
                                  'p_vibhag': activeVibhag,
                                  'p_member_id': selectedMemberId,
                                  'p_notes': notesCtrl.text.trim(),
                                  'p_event_id': selectedEventId,
                                  'p_notify_member': notifyMember,
                                },
                              ),
                            );
                            try {
                              await client.functions.invoke(
                                'send-push-notification',
                                body: {
                                  'kind': 'seva_duty',
                                  'title': cleanTitle,
                                  'date': dateStr,
                                  'time': timeStr,
                                  'vibhag': activeVibhag,
                                  if (selectedMemberId != null)
                                    'member_id': selectedMemberId,
                                },
                              );
                            } catch (_) {}
                          }

                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isEdit
                                      ? (isGu
                                          ? 'સેવા અપડેટ થઈ ગઈ!'
                                          : 'Seva duty updated!')
                                      : (isGu
                                          ? 'સેવા સફળતાપૂર્વક સોંપાઈ ગઈ!'
                                          : 'Seva duty assigned!'),
                                ),
                                backgroundColor: AppColors.successGreen,
                              ),
                            );
                          }
                        } catch (e) {
                          setDialogState(() => isSaving = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  AppErrorFormatter.format(e, isGu: isGu),
                                ),
                                backgroundColor: AppColors.errorRed,
                              ),
                            );
                          }
                        }
                      },
                      child: isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(isGu ? 'સાચવો' : 'Save'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleStatus(SevaDuty duty, bool isGu) async {
    final nextStatus = duty.isCompleted ? 'assigned' : 'completed';
    try {
      await Supabase.instance.client
          .from('seva_duties')
          .update({
            'status': nextStatus,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', duty.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppErrorFormatter.format(e, isGu: isGu)),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _deleteDuty(SevaDuty duty, bool isGu) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'સેવા દૂર કરો?' : 'Delete Seva Duty?'),
        content: Text(duty.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isGu ? 'ના' : 'No'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.errorRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'દૂર કરો' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client
          .from('seva_duties')
          .delete()
          .eq('id', duty.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppErrorFormatter.format(e, isGu: isGu)),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _openMemberChat(
    SevaDuty duty,
    Member? member,
    bool isGu,
  ) async {
    final targetId = duty.assignedMemberId;
    if (targetId == null) return;
    try {
      final cid = await ref
          .read(chatRepositoryProvider)
          .getOrCreateConversation(memberId: targetId);
      if (!mounted) return;
      final title = member != null
          ? '${member.memberNumber}. ${member.fullName}'
          : duty.assignedMemberName;
      context.push(
        '/chat/conversation/$cid',
        extra: {
          'title': title,
          if (member != null) 'subtitle': member.mobileNumber,
          'memberId': targetId,
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppErrorFormatter.format(e, isGu: isGu)),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _shareRoster(
    List<SevaDuty> duties,
    String activeVibhag,
    bool isGu,
  ) async {
    if (duties.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? 'શેર કરવા માટે કોઈ સેવા નોંધાયેલ નથી.'
                : 'No Seva duties to share.',
          ),
        ),
      );
      return;
    }
    final buf = StringBuffer()
      ..writeln('🙏 *જય સ્વામિનારાયણ* 🙏')
      ..writeln(
        isGu
            ? '📋 *નંદ કિશોર મંડળ લોયાધામ — સેવા વ્યવસ્થા (વિભાગ $activeVibhag)*'
            : '📋 *Nand Kishor Mandal Loyadham — Seva Roster (Vibhag $activeVibhag)*',
      )
      ..writeln('');
    for (var i = 0; i < duties.length; i++) {
      final d = duties[i];
      final statusIcon = d.isCompleted ? '✅' : '🔹';
      final sevak = d.assignedMemberName.isNotEmpty
          ? d.assignedMemberName
          : (isGu ? 'સૌના માટે' : 'Open');
      buf.writeln('$statusIcon ${i + 1}. *${d.title}* (${d.sevaCategory})');
      buf.writeln(
        '   📅 ${d.dutyDate}${d.dutyTime.isNotEmpty ? ' • ${d.dutyTime}' : ''} | 👤 $sevak',
      );
      if (d.notes.isNotEmpty) {
        buf.writeln('   📝 ${d.notes}');
      }
    }
    await Share.share(buf.toString().trim());
  }

  Widget _miniStatCard({
    required String label,
    required int count,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(colors: AppColors.maroonRoyalGradient)
                : const LinearGradient(colors: AppColors.royalIvoryCardGradient),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.goldBright : AppColors.goldBorder,
              width: selected ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: selected ? 0.25 : 0.10),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: RoyalFonts.display(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: selected ? AppColors.goldLight : color,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final canManage = user != null &&
        (user.isMainAdmin ||
            (user.isCoAdmin &&
                ((user.permissions?.canCreateEvent ?? false) ||
                    (user.permissions?.canEditEvent ?? false))));

    final dutiesAsync = ref.watch(sevaDutiesStreamProvider);
    final allMembersList = ref.watch(membersStreamProvider).valueOrNull ?? [];
    final memberById = <String, Member>{
      for (final m in allMembersList) m.id: m,
    };
    final activeMembers = allMembersList
        .where((m) => m.isActive && m.vibhag == activeVibhag)
        .toList();
    final vibhagEvents = (ref.watch(eventsStreamProvider).valueOrNull ?? [])
        .where((e) => e.vibhag == activeVibhag)
        .toList();
    final eventById = <String, MandalEvent>{
      for (final e in vibhagEvents) e.id: e,
    };

    final allDutiesRaw = dutiesAsync.valueOrNull ?? [];
    final vibhagDuties =
        allDutiesRaw.where((d) => d.vibhag == activeVibhag).toList();
    final totalCount = vibhagDuties.length;
    final assignedCount = vibhagDuties.where((d) => !d.isCompleted).length;
    final completedCount = vibhagDuties.where((d) => d.isCompleted).length;

    final memberSevaCounts = <String, int>{};
    for (final d in vibhagDuties) {
      if (d.assignedMemberId != null) {
        memberSevaCounts[d.assignedMemberId!] =
            (memberSevaCounts[d.assignedMemberId!] ?? 0) + 1;
      }
    }

    final duties = vibhagDuties.where((d) {
      if (_statusFilter != 'all' && d.status != _statusFilter) return false;
      if (_categoryFilter != 'all' && d.sevaCategory != _categoryFilter) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final match = d.title.toLowerCase().contains(q) ||
            d.assignedMemberName.toLowerCase().contains(q) ||
            d.sevaCategory.toLowerCase().contains(q) ||
            d.dutyDate.contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: isGu ? 'સેવા વ્યવસ્થા' : 'Seva Roster',
              subtitle: isGu
                  ? 'સભા • પ્રસાદ • માઇક • સ્વચ્છતા સેવા'
                  : 'Sabha • Prasad • Sound • Cleanliness',
              actions: [
                IconButton(
                  icon: const Icon(Icons.share_outlined, color: Colors.white),
                  tooltip: isGu ? 'સેવા લિસ્ટ શેર કરો' : 'Share Seva Roster',
                  onPressed: () => _shareRoster(duties, activeVibhag, isGu),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Column(
                children: [
                  const Center(child: VibhagSwitcherPill()),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _miniStatCard(
                        label: isGu ? 'બધી સેવા' : 'Total',
                        count: totalCount,
                        color: AppColors.primaryMaroon,
                        selected: _statusFilter == 'all',
                        onTap: () => setState(() => _statusFilter = 'all'),
                      ),
                      const SizedBox(width: 8),
                      _miniStatCard(
                        label: isGu ? 'ચાલુ / સોંપેલ' : 'Assigned',
                        count: assignedCount,
                        color: AppColors.secondarySaffron,
                        selected: _statusFilter == 'assigned',
                        onTap: () => setState(() => _statusFilter = 'assigned'),
                      ),
                      const SizedBox(width: 8),
                      _miniStatCard(
                        label: isGu ? 'પૂર્ણ થયેલ' : 'Completed',
                        count: completedCount,
                        color: AppColors.successGreen,
                        selected: _statusFilter == 'completed',
                        onTap: () =>
                            setState(() => _statusFilter = 'completed'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: isGu
                          ? 'સેવા, સેવકનું નામ કે તારીખ શોધો...'
                          : 'Search seva, sevak, or date...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: Text(isGu ? 'બધા પ્રકાર' : 'All Categories'),
                          selected: _categoryFilter == 'all',
                          onSelected: (_) =>
                              setState(() => _categoryFilter = 'all'),
                        ),
                        const SizedBox(width: 6),
                        ..._categories.map(
                          (cat) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChip(
                              label: Text(cat),
                              selected: _categoryFilter == cat,
                              onSelected: (_) => setState(
                                () => _categoryFilter =
                                    _categoryFilter == cat ? 'all' : cat,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canManage) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _quickTemplates.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (_, i) {
                          final tpl = _quickTemplates[i];
                          return ActionChip(
                            backgroundColor: AppColors.creamCard,
                            side: const BorderSide(color: AppColors.goldBorder),
                            label: Text(
                              '${tpl.emoji} + ${isGu ? tpl.titleGu : tpl.titleEn}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryMaroon,
                              ),
                            ),
                            onPressed: () => _openAssignOrEditDialog(
                              context,
                              activeVibhag: activeVibhag,
                              activeMembers: activeMembers,
                              vibhagEvents: vibhagEvents,
                              memberSevaCounts: memberSevaCounts,
                              isGu: isGu,
                              preset: tpl,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: dutiesAsync.when(
                data: (_) {
                  if (duties.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 90),
                      children: [
                        EmptyStateView(
                          icon: Icons.volunteer_activism_outlined,
                          message: canManage
                              ? (isGu
                                  ? 'આ ફિલ્ટરમાં કોઈ સેવા નોંધાયેલ નથી.\nઉપરના ક્વિક ટેમ્પલેટ કે "+ સેવા સોંપો" પર ટેપ કરી ૧ ક્લિકમાં સેવા સોંપો.'
                                  : 'No Seva duties here.\nTap any quick template above or "+ Assign Seva" to create one.')
                              : (isGu
                                  ? 'આ વિભાગમાં હજુ કોઈ સેવા સોંપાયેલ નથી.'
                                  : 'No Seva duties assigned here yet.'),
                        ),
                      ],
                    );
                  }

                  return RefreshIndicator(
                    color: AppColors.primaryMaroon,
                    onRefresh: () async {
                      ref.invalidate(sevaDutiesStreamProvider);
                      ref.invalidate(membersStreamProvider);
                      await Future<void>.delayed(
                        const Duration(milliseconds: 400),
                      );
                    },
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 94),
                      itemCount: duties.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final duty = duties[i];
                        final isMine = user?.memberId != null &&
                            duty.assignedMemberId == user!.memberId;
                        final assignedMember = duty.assignedMemberId != null
                            ? memberById[duty.assignedMemberId!]
                            : null;
                        final linkedEvent = duty.eventId != null
                            ? eventById[duty.eventId!]
                            : null;
                        final avatarUrl = assignedMember?.displayChatPhotoUrl;

                        return Animated3DEntrance(
                          index: i,
                          child: RoyalFiligreeCard(
                            glowColor: isMine
                                ? AppColors.primaryMaroon
                                : (duty.isCompleted
                                    ? AppColors.royalEmerald
                                    : AppColors.accentGold),
                            borderColor: isMine
                                ? AppColors.primaryMaroon
                                : (duty.isCompleted
                                    ? AppColors.successGreen
                                    : AppColors.goldBright),
                            cornerLength: 13,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.creamCard,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: AppColors.goldBorder,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _categoryIcon(duty.sevaCategory),
                                            size: 13.5,
                                            color: AppColors.primaryMaroon,
                                          ),
                                          const SizedBox(width: 4),
                                          TranslatedText(
                                            duty.sevaCategory,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primaryMaroon,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isMine) ...[
                                      const SizedBox(width: 6),
                                      StatusBadge(
                                        label: isGu ? 'મારી સેવા' : 'My Duty',
                                        color: AppColors.primaryMaroon,
                                      ),
                                    ],
                                    const Spacer(),
                                    StatusBadge(
                                      label: duty.isCompleted
                                          ? (isGu ? 'પૂર્ણ' : 'Completed')
                                          : (isGu ? 'સોંપેલ' : 'Assigned'),
                                      color: duty.isCompleted
                                          ? AppColors.successGreen
                                          : AppColors.secondarySaffron,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: const LinearGradient(
                                          colors: AppColors.goldMetallicGradient,
                                        ),
                                      ),
                                      child: CircleAvatar(
                                        radius: 21,
                                        backgroundColor: AppColors.primaryMaroon,
                                        child: avatarUrl != null
                                            ? ClipOval(
                                                child: Image.network(
                                                  avatarUrl,
                                                  width: 42,
                                                  height: 42,
                                                  fit: BoxFit.cover,
                                                  alignment:
                                                      const Alignment(0, -0.78),
                                                  errorBuilder: (_, __, ___) =>
                                                      Icon(
                                                    _categoryIcon(
                                                      duty.sevaCategory,
                                                    ),
                                                    color: AppColors.goldLight,
                                                    size: 20,
                                                  ),
                                                ),
                                              )
                                            : (assignedMember != null
                                                ? Text(
                                                    '#${assignedMember.memberNumber}',
                                                    style: const TextStyle(
                                                      color: AppColors.goldLight,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  )
                                                : Icon(
                                                    _categoryIcon(
                                                      duty.sevaCategory,
                                                    ),
                                                    color: AppColors.goldLight,
                                                    size: 20,
                                                  )),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          TranslatedText(
                                            duty.title,
                                            style: RoyalFonts.display(
                                              fontSize: 16.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.isDark(context)
                                                  ? AppColors.goldLight
                                                  : AppColors.primaryMaroon,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '📅 ${duty.dutyDate}${duty.dutyTime.isNotEmpty ? ' • 🕒 ${duty.dutyTime}' : ''}',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: AppColors.textMuted(context),
                                            ),
                                          ),
                                          if (duty.assignedMemberName
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            TranslatedText(
                                              duty.assignedMemberName,
                                              isPersonName: true,
                                              prefix: assignedMember != null
                                                  ? '#${assignedMember.memberNumber} • '
                                                  : (isGu
                                                      ? 'સેવક: '
                                                      : 'Sevak: '),
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    AppColors.textMain(context),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (linkedEvent != null) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.backgroundWarm,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppColors.goldBorder
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                    child: TranslatedText(
                                      linkedEvent.name,
                                      prefix: isGu ? '🎊 કાર્યક્રમ: ' : '🎊 Event: ',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primaryMaroon,
                                      ),
                                    ),
                                  ),
                                ],
                                if (duty.notes.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  TranslatedText(
                                    duty.notes,
                                    prefix: '📝 ',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                                if (canManage) ...[
                                  const Divider(height: 16),
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: 4,
                                    runSpacing: 4,
                                    children: [
                                      if (assignedMember != null)
                                        IconButton(
                                          tooltip: isGu
                                              ? 'સેવકને કોલ કરો'
                                              : 'Call Sevak',
                                          onPressed: () => ref
                                              .read(memberRepositoryProvider)
                                              .openDialer(
                                                assignedMember.mobileNumber,
                                              ),
                                          icon: const Icon(
                                            Icons.call_outlined,
                                            size: 19,
                                            color: AppColors.royalEmerald,
                                          ),
                                        ),
                                      if (duty.assignedMemberId != null)
                                        IconButton(
                                          tooltip: isGu
                                              ? 'ચેટમાં મેસેજ કરો'
                                              : 'Message in Chat',
                                          onPressed: () => _openMemberChat(
                                            duty,
                                            assignedMember,
                                            isGu,
                                          ),
                                          icon: const Icon(
                                            Icons.chat_outlined,
                                            size: 19,
                                            color: AppColors.primaryMaroon,
                                          ),
                                        ),
                                      IconButton(
                                        tooltip:
                                            isGu ? 'ફેરફાર કરો' : 'Edit Seva',
                                        onPressed: () =>
                                            _openAssignOrEditDialog(
                                          context,
                                          activeVibhag: activeVibhag,
                                          activeMembers: activeMembers,
                                          vibhagEvents: vibhagEvents,
                                          memberSevaCounts: memberSevaCounts,
                                          isGu: isGu,
                                          existing: duty,
                                        ),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 19,
                                          color: AppColors.primaryMaroon,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () =>
                                            _toggleStatus(duty, isGu),
                                        icon: Icon(
                                          duty.isCompleted
                                              ? Icons.replay_rounded
                                              : Icons.check_circle_outline,
                                          size: 18,
                                          color: duty.isCompleted
                                              ? AppColors.secondarySaffron
                                              : AppColors.successGreen,
                                        ),
                                        label: Text(
                                          duty.isCompleted
                                              ? (isGu ? 'ફરી સોંપો' : 'Reopen')
                                              : (isGu
                                                  ? 'પૂર્ણ કરો'
                                                  : 'Mark Done'),
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: () =>
                                            _deleteDuty(duty, isGu),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 19,
                                          color: AppColors.errorRed,
                                        ),
                                        tooltip: isGu ? 'દૂર કરો' : 'Delete',
                                      ),
                                    ],
                                  ),
                                ],
                              ],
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
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _openAssignOrEditDialog(
                context,
                activeVibhag: activeVibhag,
                activeMembers: activeMembers,
                vibhagEvents: vibhagEvents,
                memberSevaCounts: memberSevaCounts,
                isGu: isGu,
              ),
              backgroundColor: AppColors.primaryMaroon,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(isGu ? 'સેવા સોંપો' : 'Assign Seva'),
            )
          : null,
    );
  }
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/models/app_user.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';

class _NiyamItem {
  final String key;
  final String titleGu;
  final String titleEn;
  final String subtitleGu;
  final String subtitleEn;
  final String iconKey;

  const _NiyamItem({
    required this.key,
    required this.titleGu,
    required this.titleEn,
    required this.subtitleGu,
    required this.subtitleEn,
    required this.iconKey,
  });

  IconData get icon => _iconFromKey(iconKey);

  Map<String, dynamic> toMap() => {
        'key': key,
        'title_gu': titleGu,
        'title_en': titleEn,
        'subtitle_gu': subtitleGu,
        'subtitle_en': subtitleEn,
        'icon': iconKey,
      };

  factory _NiyamItem.fromMap(Map<String, dynamic> m) {
    final tGu = (m['title_gu'] ?? m['title_en'] ?? '').toString().trim();
    final tEn = (m['title_en'] ?? m['title_gu'] ?? '').toString().trim();
    final sGu = (m['subtitle_gu'] ?? m['subtitle_en'] ?? '').toString().trim();
    final sEn = (m['subtitle_en'] ?? m['subtitle_gu'] ?? '').toString().trim();
    return _NiyamItem(
      key: (m['key'] ?? 'niyam_${tGu.hashCode}').toString(),
      titleGu: tGu,
      titleEn: tEn,
      subtitleGu: sGu,
      subtitleEn: sEn,
      iconKey: (m['icon'] ?? 'star').toString(),
    );
  }

  static IconData _iconFromKey(String k) {
    switch (k) {
      case 'mala':
        return Icons.brightness_7_rounded;
      case 'book':
        return Icons.menu_book_rounded;
      case 'stories':
        return Icons.auto_stories_rounded;
      case 'spa':
        return Icons.spa_rounded;
      case 'aarti':
        return Icons.local_fire_department_rounded;
      case 'heart':
        return Icons.favorite_rounded;
      default:
        return Icons.star_rounded;
    }
  }
}

const Map<String, String> _iconLabelsGu = {
  'mala': 'માળા',
  'book': 'વચનામૃત',
  'stories': 'શાસ્ત્ર',
  'spa': 'તિલક',
  'aarti': 'આરતી',
  'heart': 'સત્સંગ',
  'star': 'નિયમ',
};

const List<_NiyamItem> _defaultNiyams = [
  _NiyamItem(
    key: 'mala',
    titleGu: 'સવારે ૫ માળા',
    titleEn: 'Morning 5 Mala',
    subtitleGu: 'સ્વામિનારાયણ મહામંત્રની નિયમિત માળા',
    subtitleEn: 'Daily Swaminarayan Mahamantra Mala',
    iconKey: 'mala',
  ),
  _NiyamItem(
    key: 'vachanamrut',
    titleGu: 'વચનામૃત / સત્સંગ વાંચન',
    titleEn: 'Vachanamrut / Satsang Reading',
    subtitleGu: 'રોજ ઓછામાં ઓછું ૧ પ્રકરણ વાંચવું',
    subtitleEn: 'Read at least 1 chapter daily',
    iconKey: 'book',
  ),
  _NiyamItem(
    key: 'shikshapatri',
    titleGu: 'શિક્ષાપત્રી પાઠ',
    titleEn: 'Shikshapatri Path',
    subtitleGu: 'નિત્ય શિક્ષાપત્રી શ્લોક વાંચન / સ્મરણ',
    subtitleEn: 'Daily Shikshapatri reading & reflection',
    iconKey: 'stories',
  ),
  _NiyamItem(
    key: 'tilak',
    titleGu: 'તિલક - ચાંદલો',
    titleEn: 'Tilak - Chandlo',
    subtitleGu: 'સ્નાન બાદ નિયમિત તિલક-ચાંદલો',
    subtitleEn: 'Daily Tilak-Chandlo after bath',
    iconKey: 'spa',
  ),
  _NiyamItem(
    key: 'aarti_gharsabha',
    titleGu: 'સાંજની આરતી / ઘરસભા',
    titleEn: 'Evening Aarti / Gharsabha',
    subtitleGu: 'પરિવાર સાથે આરતી અને સત્સંગ ગોષ્ઠિ',
    subtitleEn: 'Evening Aarti & family Satsang',
    iconKey: 'aarti',
  ),
  _NiyamItem(
    key: 'kusang_tyag',
    titleGu: 'વ્યસન-કુસંગ ત્યાગ / સત્સંગ શ્રવણ',
    titleEn: 'Satsang Shravan & Pure Conduct',
    subtitleGu: 'કથા-કીર્તન શ્રવણ અને શુદ્ધ આચરણ',
    subtitleEn: 'Listening to Katha-Kirtan & pure living',
    iconKey: 'heart',
  ),
];

class NiyamDiaryScreen extends ConsumerStatefulWidget {
  const NiyamDiaryScreen({super.key});

  static const String _configKey = 'niyam_options';
  static const String _cacheKey = 'cached_niyam_options_json';

  static String _dateKey(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  static String _prefKey(String userId, String dateStr, String niyamKey) =>
      'niyam_diary_${userId}_${dateStr}_$niyamKey';

  static List<_NiyamItem> _decodeItems(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return _defaultNiyams;
    try {
      final list = jsonDecode(rawJson) as List<dynamic>;
      final parsed = list
          .whereType<Map>()
          .map((e) => _NiyamItem.fromMap(Map<String, dynamic>.from(e)))
          .where((e) => e.titleGu.isNotEmpty || e.titleEn.isNotEmpty)
          .toList();
      return parsed.isNotEmpty ? parsed : _defaultNiyams;
    } catch (_) {
      return _defaultNiyams;
    }
  }

  /// Returns consecutive days (including today or yesterday) with >= half (up to 3) niyams completed.
  static Future<int> getStreakDays(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final items = _decodeItems(prefs.getString(_cacheKey));
    final threshold = (items.length / 2).ceil().clamp(1, 3);
    var streak = 0;
    final now = DateTime.now();
    for (var offset = 0; offset < 60; offset++) {
      final d = now.subtract(Duration(days: offset));
      final dateStr = _dateKey(d);
      var count = 0;
      for (final item in items) {
        if (prefs.getBool(_prefKey(userId, dateStr, item.key)) == true) {
          count++;
        }
      }
      if (count >= threshold) {
        streak++;
      } else if (offset == 0) {
        continue;
      } else {
        break;
      }
    }
    return streak;
  }

  @override
  ConsumerState<NiyamDiaryScreen> createState() => _NiyamDiaryScreenState();
}

class _NiyamDiaryScreenState extends ConsumerState<NiyamDiaryScreen> {
  DateTime _selectedDate = DateTime.now();
  List<_NiyamItem> _items = List.of(_defaultNiyams);
  Map<String, bool> _checked = {};
  int _streak = 0;
  bool _loading = true;

  // Admin Report state
  int _adminTab = 0; // 0 = Members Report, 1 = Edit/Options
  String _adminVibhagFilter = 'ALL'; // 'ALL' | 'A' | 'B'
  String _adminStatusFilter = 'ALL'; // 'ALL' | 'DONE' | 'PENDING'
  String _adminSearch = '';
  bool _loadingReport = false;
  Map<String, List<String>> _reportLogsByMemberId = {};

  String? get _memberId => ref.read(currentAppUserProvider).valueOrNull?.memberId;

  String get _userId =>
      _memberId ??
      ref.read(currentAppUserProvider).valueOrNull?.uid ??
      'guest';

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    final prefs = await SharedPreferences.getInstance();
    var loadedItems =
        NiyamDiaryScreen._decodeItems(prefs.getString(NiyamDiaryScreen._cacheKey));

    if (SupabaseConfig.isConfigured) {
      try {
        final row = await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client
              .from('app_config')
              .select('value')
              .eq('key', NiyamDiaryScreen._configKey)
              .maybeSingle(),
        );
        final val = row?['value'];
        if (val is Map && val['items'] is List) {
          final raw = jsonEncode(val['items']);
          final remoteItems = NiyamDiaryScreen._decodeItems(raw);
          if (remoteItems.isNotEmpty) {
            loadedItems = remoteItems;
            await prefs.setString(NiyamDiaryScreen._cacheKey, raw);
          }
        }
      } catch (_) {}
    }

    _items = loadedItems;
    final user = ref.read(currentAppUserProvider).valueOrNull;
    if (user?.role == UserRole.coAdmin) {
      _adminVibhagFilter = user!.vibhag;
    }
    await _loadDay();
    if (user?.role == UserRole.mainAdmin || user?.role == UserRole.coAdmin) {
      await _loadAdminReport();
    }
  }

  Future<void> _loadDay() async {
    final prefs = await SharedPreferences.getInstance();
    final dateStr = NiyamDiaryScreen._dateKey(_selectedDate);
    final map = <String, bool>{};
    for (final item in _items) {
      map[item.key] =
          prefs.getBool(NiyamDiaryScreen._prefKey(_userId, dateStr, item.key)) ??
              false;
    }

    // Merge from Supabase if member has synced logs on this date
    if (SupabaseConfig.isConfigured && (_memberId ?? '').isNotEmpty) {
      try {
        final row = await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client
              .from('member_niyam_logs')
              .select('completed_keys')
              .eq('member_id', _memberId!)
              .eq('log_date', dateStr)
              .maybeSingle(),
        );
        if (row != null && row['completed_keys'] is List) {
          final remoteKeys = (row['completed_keys'] as List)
              .map((e) => e.toString())
              .toSet();
          for (final item in _items) {
            final isDone = remoteKeys.contains(item.key);
            map[item.key] = isDone;
            await prefs.setBool(
              NiyamDiaryScreen._prefKey(_userId, dateStr, item.key),
              isDone,
            );
          }
        }
      } catch (_) {}
    }

    final streak = await NiyamDiaryScreen.getStreakDays(_userId);
    if (!mounted) return;
    setState(() {
      _checked = map;
      _streak = streak;
      _loading = false;
    });
  }

  Future<void> _loadAdminReport() async {
    if (!SupabaseConfig.isConfigured) return;
    if (mounted) setState(() => _loadingReport = true);
    try {
      final dateStr = NiyamDiaryScreen._dateKey(_selectedDate);
      final rows = await SupabaseConfig.runWithAuthRetry(
        () => Supabase.instance.client
            .from('member_niyam_logs')
            .select('member_id, completed_keys')
            .eq('log_date', dateStr),
      );
      final map = <String, List<String>>{};
      for (final raw in (rows as List<dynamic>)) {
        final m = Map<String, dynamic>.from(raw as Map);
        final mid = m['member_id']?.toString() ?? '';
        if (mid.isEmpty) continue;
        final keys = (m['completed_keys'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        map[mid] = keys;
      }
      if (mounted) {
        setState(() {
          _reportLogsByMemberId = map;
          _loadingReport = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingReport = false);
    }
  }

  Future<void> _toggle(String key) async {
    HapticFeedback.selectionClick();
    final nextVal = !(_checked[key] ?? false);
    setState(() => _checked[key] = nextVal);
    final prefs = await SharedPreferences.getInstance();
    final dateStr = NiyamDiaryScreen._dateKey(_selectedDate);
    await prefs.setBool(
      NiyamDiaryScreen._prefKey(_userId, dateStr, key),
      nextVal,
    );

    // Sync to Supabase for Admin tracking
    if (SupabaseConfig.isConfigured && (_memberId ?? '').isNotEmpty) {
      final completedKeys = _checked.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList();
      try {
        await SupabaseConfig.runWithAuthRetry(
          () => Supabase.instance.client.rpc(
            'upsert_member_niyam_log',
            params: {
              'p_log_date': dateStr,
              'p_completed_keys': completedKeys,
              'p_total_items': _items.length,
            },
          ),
        );
      } catch (_) {}
    }

    final streak = await NiyamDiaryScreen.getStreakDays(_userId);
    if (mounted) setState(() => _streak = streak);
  }

  Future<void> _saveRemoteItems(List<_NiyamItem> updated, bool isGu) async {
    final rawList = updated.map((e) => e.toMap()).toList();
    await SupabaseConfig.runWithAuthRetry(
      () => Supabase.instance.client.from('app_config').upsert({
        'key': NiyamDiaryScreen._configKey,
        'value': {'items': rawList},
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(NiyamDiaryScreen._cacheKey, jsonEncode(rawList));
    _items = updated;
    await _loadDay();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? 'નિયમ ડાયરીના વિકલ્પો સેવ થઈ ગયા છે ✓'
                : 'Niyam options saved ✓',
          ),
          backgroundColor: AppColors.royalEmerald,
        ),
      );
    }
  }

  Future<void> _openAdminEditSheet(bool isGu) async {
    final working = List<_NiyamItem>.from(_items);
    bool saving = false;

    Future<_NiyamItem?> editSingleItem({_NiyamItem? existing}) async {
      final tGuCtrl = TextEditingController(text: existing?.titleGu ?? '');
      final tEnCtrl = TextEditingController(text: existing?.titleEn ?? '');
      final sGuCtrl = TextEditingController(text: existing?.subtitleGu ?? '');
      final sEnCtrl = TextEditingController(text: existing?.subtitleEn ?? '');
      String iconKey = existing?.iconKey ?? 'star';

      final saved = await showDialog<_NiyamItem>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(
              existing == null
                  ? (isGu ? 'નવો નિયમ ઉમેરો' : 'Add Niyam')
                  : (isGu ? 'નિયમ એડિટ કરો' : 'Edit Niyam'),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: tGuCtrl,
                    decoration: InputDecoration(
                      labelText: isGu ? 'નામ (ગુજરાતી) *' : 'Title (Gujarati) *',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: tEnCtrl,
                    decoration: InputDecoration(
                      labelText: isGu ? 'નામ (English)' : 'Title (English)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: sGuCtrl,
                    decoration: InputDecoration(
                      labelText:
                          isGu ? 'વિગત (ગુજરાતી)' : 'Subtitle (Gujarati)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: sEnCtrl,
                    decoration: InputDecoration(
                      labelText: isGu ? 'વિગત (English)' : 'Subtitle (English)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _iconLabelsGu.entries.map((entry) {
                      final selected = iconKey == entry.key;
                      return ChoiceChip(
                        avatar: Icon(
                          _NiyamItem._iconFromKey(entry.key),
                          size: 16,
                        ),
                        label: Text(entry.value,
                            style: const TextStyle(fontSize: 11.5)),
                        selected: selected,
                        onSelected: (_) => setDlg(() => iconKey = entry.key),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isGu ? 'રદ કરો' : 'Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final tGu = tGuCtrl.text.trim();
                  final tEn = tEnCtrl.text.trim();
                  if (tGu.isEmpty && tEn.isEmpty) return;
                  Navigator.of(ctx).pop(
                    _NiyamItem(
                      key: existing?.key ??
                          'niyam_${DateTime.now().millisecondsSinceEpoch}',
                      titleGu: tGu.isNotEmpty ? tGu : tEn,
                      titleEn: tEn.isNotEmpty ? tEn : tGu,
                      subtitleGu: sGuCtrl.text.trim().isNotEmpty
                          ? sGuCtrl.text.trim()
                          : sEnCtrl.text.trim(),
                      subtitleEn: sEnCtrl.text.trim().isNotEmpty
                          ? sEnCtrl.text.trim()
                          : sGuCtrl.text.trim(),
                      iconKey: iconKey,
                    ),
                  );
                },
                child: Text(isGu ? 'ઉમેરો / સાચવો' : 'Apply'),
              ),
            ],
          ),
        ),
      );
      tGuCtrl.dispose();
      tEnCtrl.dispose();
      sGuCtrl.dispose();
      sEnCtrl.dispose();
      return saved;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      color: AppColors.primaryMaroon,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isGu ? 'નિયમ વિકલ્પો મેનેજ કરો' : 'Manage Niyam Options',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textMain(sheetCtx),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: saving
                          ? null
                          : () {
                              setSheet(() {
                                working
                                  ..clear()
                                  ..addAll(_defaultNiyams);
                              });
                            },
                      child: Text(isGu ? 'ડિફોલ્ટ' : 'Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: working.length,
                    itemBuilder: (_, idx) {
                      final item = working[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            item.icon,
                            color: AppColors.primaryMaroon,
                          ),
                          title: Text(
                            isGu ? item.titleGu : item.titleEn,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            isGu ? item.subtitleGu : item.subtitleEn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: saving
                                    ? null
                                    : () async {
                                        final edited = await editSingleItem(
                                            existing: item);
                                        if (edited != null) {
                                          setSheet(() => working[idx] = edited);
                                        }
                                      },
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: AppColors.errorRed,
                                ),
                                onPressed: saving || working.length <= 1
                                    ? null
                                    : () => setSheet(() => working.removeAt(idx)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: saving
                            ? null
                            : () async {
                                final added = await editSingleItem();
                                if (added != null) {
                                  setSheet(() => working.add(added));
                                }
                              },
                        icon: const Icon(Icons.add_rounded),
                        label: Text(isGu ? 'નવો નિયમ' : 'Add Niyam'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: saving || working.isEmpty
                            ? null
                            : () async {
                                setSheet(() => saving = true);
                                try {
                                  await _saveRemoteItems(working, isGu);
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                } catch (e) {
                                  if (sheetCtx.mounted) {
                                    setSheet(() => saving = false);
                                    ScaffoldMessenger.of(sheetCtx).showSnackBar(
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
                        icon: const Icon(Icons.save_rounded),
                        label: Text(isGu ? 'સેવ કરો' : 'Save All'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  void _changeDate(int deltaDays) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: deltaDays));
    });
    _loadDay();
    final user = ref.read(currentAppUserProvider).valueOrNull;
    if (user?.role == UserRole.mainAdmin || user?.role == UserRole.coAdmin) {
      _loadAdminReport();
    }
  }

  Widget _buildDateSwitcherHeader(bool isGu, {required Widget bottomRow}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.maroonRoyalGradient,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryMaroon.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () => _changeDate(-1),
                icon: const Icon(
                  Icons.chevron_left_rounded,
                  color: Colors.white,
                ),
              ),
              Column(
                children: [
                  Text(
                    _isToday
                        ? (isGu ? 'આજનો દિવસ' : 'Today')
                        : DateFormat('dd MMM yyyy').format(_selectedDate),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    DateFormat('EEEE').format(_selectedDate),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: _isToday ? null : () => _changeDate(1),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: _isToday ? Colors.white30 : Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          bottomRow,
        ],
      ),
    );
  }

  Widget _buildAdminReportTab(BuildContext context, bool isGu, AppUser? user) {
    final allMembers = ref.watch(membersStreamProvider).valueOrNull ?? [];
    final activeMembers = allMembers
        .where((m) => m.isActive)
        .where((m) =>
            _adminVibhagFilter == 'ALL' || m.vibhag == _adminVibhagFilter)
        .toList()
      ..sort((a, b) => a.memberNumber.compareTo(b.memberNumber));

    final itemTitleByKey = {
      for (final item in _items)
        item.key: isGu ? item.titleGu : item.titleEn,
    };

    var filledCount = 0;
    for (final m in activeMembers) {
      if ((_reportLogsByMemberId[m.id] ?? const []).isNotEmpty) {
        filledCount++;
      }
    }

    final query = _adminSearch.trim().toLowerCase();
    final filtered = activeMembers.where((m) {
      final keys = _reportLogsByMemberId[m.id] ?? const [];
      if (_adminStatusFilter == 'DONE' && keys.isEmpty) return false;
      if (_adminStatusFilter == 'PENDING' && keys.isNotEmpty) return false;
      if (query.isNotEmpty) {
        final matchName = m.fullName.toLowerCase().contains(query);
        final matchNo = '#${m.memberNumber}'.contains(query) ||
            m.memberNumber.toString() == query;
        if (!matchName && !matchNo) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadAdminReport,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          _buildDateSwitcherHeader(
            isGu,
            bottomRow: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isGu
                      ? 'નિયમ ભરેલ: $filledCount / ${activeMembers.length} સભ્યો'
                      : 'Filled: $filledCount / ${activeMembers.length} members',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.accentGold.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    activeMembers.isEmpty
                        ? '0%'
                        : '${((filledCount / activeMembers.length) * 100).round()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (user?.role == UserRole.mainAdmin)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final v in ['ALL', 'A', 'B'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          v == 'ALL'
                              ? (isGu ? 'બધા વિભાગ' : 'All Vibhags')
                              : (isGu ? 'વિભાગ $v' : 'Vibhag $v'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: _adminVibhagFilter == v,
                        onSelected: (_) =>
                            setState(() => _adminVibhagFilter = v),
                      ),
                    ),
                  for (final s in ['ALL', 'DONE', 'PENDING'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          s == 'ALL'
                              ? (isGu ? 'બધા' : 'All')
                              : s == 'DONE'
                                  ? (isGu ? 'ભર્યા છે ✓' : 'Filled ✓')
                                  : (isGu ? 'બાકી છે' : 'Pending'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: _adminStatusFilter == s,
                        onSelected: (_) =>
                            setState(() => _adminStatusFilter = s),
                      ),
                    ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 6,
              children: [
                for (final s in ['ALL', 'DONE', 'PENDING'])
                  ChoiceChip(
                    label: Text(
                      s == 'ALL'
                          ? (isGu ? 'બધા' : 'All')
                          : s == 'DONE'
                              ? (isGu ? 'ભર્યા છે ✓' : 'Filled ✓')
                              : (isGu ? 'બાકી છે' : 'Pending'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _adminStatusFilter == s,
                    onSelected: (_) => setState(() => _adminStatusFilter = s),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => _adminSearch = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: isGu
                  ? 'સભ્યનું નામ કે નંબર શોધો...'
                  : 'Search member name or #...',
              isDense: true,
              filled: true,
              fillColor: AppColors.cardBg(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.cardBorder(context)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_loadingReport)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  isGu ? 'કોઈ સભ્ય મળ્યા નથી' : 'No members found',
                  style: TextStyle(color: AppColors.textMuted(context)),
                ),
              ),
            )
          else
            ...filtered.map((m) {
              final keys = _reportLogsByMemberId[m.id] ?? const [];
              final doneCnt = keys.length;
              final total = _items.length;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.cardBg(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: doneCnt > 0
                        ? AppColors.royalEmerald.withValues(alpha: 0.55)
                        : AppColors.cardBorder(context),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TranslatedText(
                            m.fullName,
                            isPersonName: true,
                            prefix: '#${m.memberNumber} ',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: AppColors.textMain(context),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (doneCnt > 0
                                    ? AppColors.royalEmerald
                                    : AppColors.errorRed)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            doneCnt > 0
                                ? '$doneCnt / $total'
                                : (isGu ? 'આજે બાકી' : 'Pending'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: doneCnt > 0
                                  ? AppColors.royalEmerald
                                  : AppColors.errorRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (keys.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: keys.map((k) {
                          final label = itemTitleByKey[k] ?? k;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.royalEmerald
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '✓ $label',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.royalEmerald,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildMyChecklistTab(bool isGu) {
    final completedCount = _checked.values.where((v) => v).length;
    final total = _items.length;
    final progress = total > 0 ? completedCount / total : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _buildDateSwitcherHeader(
          isGu,
          bottomRow: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.accentGold,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isGu
                        ? 'પૂર્ણ: $completedCount / $total (${(progress * 100).round()}%)'
                        : 'Completed: $completedCount / $total (${(progress * 100).round()}%)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.accentGold.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      isGu
                          ? '🔥 સતત $_streak દિવસ'
                          : '🔥 $_streak Day Streak',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ..._items.map((item) {
          final done = _checked[item.key] ?? false;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.cardBg(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: done
                    ? AppColors.royalEmerald.withValues(alpha: 0.7)
                    : AppColors.cardBorder(context),
                width: done ? 1.4 : 1,
              ),
            ),
            child: CheckboxListTile(
              value: done,
              onChanged: (_) => _toggle(item.key),
              activeColor: AppColors.royalEmerald,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              secondary: CircleAvatar(
                backgroundColor:
                    (done ? AppColors.royalEmerald : AppColors.primaryMaroon)
                        .withValues(alpha: 0.14),
                child: Icon(
                  item.icon,
                  color: done ? AppColors.royalEmerald : AppColors.primaryMaroon,
                ),
              ),
              title: Text(
                isGu ? item.titleGu : item.titleEn,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMain(context),
                  decoration: done ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                isGu ? item.subtitleGu : item.subtitleEn,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted(context),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final canEdit =
        user?.role == UserRole.mainAdmin || user?.role == UserRole.coAdmin;

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: isGu ? 'નિયમ / સત્સંગ ડાયરી' : 'Niyam / Satsang Diary',
              subtitle: isGu
                  ? 'દૈનિક નિયમ-ધર્મ અને સત્સંગ નોંધ'
                  : 'Daily Niyam & Satsang tracker',
              leading: IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
              actions: canEdit
                  ? [
                      IconButton(
                        tooltip: isGu ? 'નિયમ એડિટ કરો' : 'Edit Niyams',
                        icon: const Icon(
                          Icons.edit_note_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => _openAdminEditSheet(isGu),
                      ),
                    ]
                  : null,
            ),
            if (canEdit)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: SegmentedButton<int>(
                  segments: [
                    ButtonSegment<int>(
                      value: 0,
                      icon: const Icon(Icons.fact_check_outlined, size: 17),
                      label: Text(
                        isGu ? 'સભ્યોનો રિપોર્ટ' : 'Member Report',
                      ),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      icon: const Icon(Icons.checklist_rounded, size: 17),
                      label: Text(
                        isGu ? 'નિયમ યાદી' : 'Niyam List',
                      ),
                    ),
                  ],
                  selected: {_adminTab},
                  onSelectionChanged: (val) =>
                      setState(() => _adminTab = val.first),
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : (canEdit && _adminTab == 0)
                      ? _buildAdminReportTab(context, isGu, user)
                      : _buildMyChecklistTab(isGu),
            ),
          ],
        ),
      ),
    );
  }
}

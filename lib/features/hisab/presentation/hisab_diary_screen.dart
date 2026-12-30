import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_magic.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';

class HisabEntry {
  final String id;
  final String vibhag;
  final String entryType;
  final String category;
  final String title;
  final double amount;
  final String entryDate;
  final String notes;

  const HisabEntry({
    required this.id,
    required this.vibhag,
    required this.entryType,
    required this.category,
    required this.title,
    required this.amount,
    required this.entryDate,
    this.notes = '',
  });

  bool get isIncome => entryType == 'income';

  factory HisabEntry.fromMap(Map<String, dynamic> map) {
    return HisabEntry(
      id: (map['id'] ?? '').toString(),
      vibhag: (map['vibhag'] ?? 'A').toString(),
      entryType: (map['entry_type'] ?? 'expense').toString(),
      category: (map['category'] ?? 'પ્રસાદ').toString(),
      title: (map['title'] ?? '').toString(),
      amount: (num.tryParse((map['amount'] ?? 0).toString()) ?? 0).toDouble(),
      entryDate: (map['entry_date'] ?? '').toString(),
      notes: (map['notes'] ?? '').toString(),
    );
  }
}

class HisabDiaryScreen extends ConsumerStatefulWidget {
  const HisabDiaryScreen({super.key});

  @override
  ConsumerState<HisabDiaryScreen> createState() => _HisabDiaryScreenState();
}

class _HisabDiaryScreenState extends ConsumerState<HisabDiaryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<HisabEntry> _entries = [];
  bool _loading = true;
  String? _error;
  String _period = 'month'; // 'month' | 'prev_month' | 'all'
  String _searchQuery = '';
  String _selectedCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    if (!SupabaseConfig.isConfigured) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await SupabaseConfig.runWithAuthRetry(
        () => Supabase.instance.client
            .from('mandal_expenses')
            .select()
            .order('entry_date', ascending: false)
            .order('created_at', ascending: false),
      );
      final parsed = (rows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(HisabEntry.fromMap)
          .toList();
      if (mounted) {
        setState(() {
          _entries = parsed;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final isGu = AppLocalizations.of(context)?.localeName == 'gu';
        final raw = e.toString();
        final missingTable = raw.contains('42P01') ||
            raw.contains('PGRST205') ||
            raw.contains('mandal_expenses');
        setState(() {
          _error = missingTable
              ? (isGu
                  ? 'Supabase SQL Editor માં 045_mandal_expenses.sql રન કરવાનું બાકી છે. તે રન કર્યા પછી "ફરી પ્રયાસ" દબાવો.'
                  : 'Please run 045_mandal_expenses.sql in Supabase SQL Editor, then tap Retry.')
              : AppErrorFormatter.format(e, isGu: isGu);
          _loading = false;
        });
      }
    }
  }

  List<HisabEntry> _filteredByPeriod(String vibhag) {
    final now = DateTime.now();
    final curYm = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final prevDate = DateTime(now.year, now.month - 1, 1);
    final prevYm =
        '${prevDate.year}-${prevDate.month.toString().padLeft(2, '0')}';

    return _entries.where((e) {
      if (e.vibhag != vibhag) return false;
      if (_period == 'month') return e.entryDate.startsWith(curYm);
      if (_period == 'prev_month') return e.entryDate.startsWith(prevYm);
      return true;
    }).toList();
  }

  List<HisabEntry> _filteredAll(String vibhag) {
    final q = _searchQuery.trim().toLowerCase();
    return _filteredByPeriod(vibhag).where((e) {
      if (_selectedCategory != 'ALL' && e.category != _selectedCategory) {
        return false;
      }
      if (q.isNotEmpty) {
        return e.title.toLowerCase().contains(q) ||
            e.category.toLowerCase().contains(q) ||
            e.notes.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  String _formatRupees(double val) => '₹${val.round()}';

  Color _categoryColor(String cat) {
    if (cat.contains('પ્રસાદ') || cat.contains('Prasad')) {
      return AppColors.secondarySaffron;
    }
    if (cat.contains('ફૂલ') || cat.contains('Flower')) {
      return AppColors.lotusPink;
    }
    if (cat.contains('મંડપ') || cat.contains('Sound')) {
      return AppColors.royalSapphire;
    }
    if (cat.contains('ડેકોરેશન') || cat.contains('Decor')) {
      return AppColors.peacockTeal;
    }
    if (cat.contains('ભેટ') || cat.contains('Donation')) {
      return AppColors.royalEmerald;
    }
    return AppColors.goldDeep;
  }

  IconData _categoryIcon(String cat) {
    if (cat.contains('પ્રસાદ') || cat.contains('Prasad')) {
      return Icons.restaurant_rounded;
    }
    if (cat.contains('ફૂલ') || cat.contains('Flower')) {
      return Icons.local_florist_rounded;
    }
    if (cat.contains('મંડપ') || cat.contains('Sound')) {
      return Icons.campaign_rounded;
    }
    if (cat.contains('ડેકોરેશન') || cat.contains('Decor')) {
      return Icons.auto_awesome_rounded;
    }
    if (cat.contains('ભેટ') || cat.contains('Donation')) {
      return Icons.volunteer_activism_rounded;
    }
    return Icons.receipt_long_rounded;
  }

  Future<void> _exportPdf({
    required String vibhag,
    required List<HisabEntry> list,
    required double totalIncome,
    required double totalExpense,
    required double balance,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              'Nand Kishor Mandal Loyadham — Hisab Statement (Vibhag $vibhag)',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Total Income: Rs.${totalIncome.round()}   |   Total Expense: Rs.${totalExpense.round()}   |   Balance: Rs.${balance.round()}',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Type', 'Category', 'Title', 'Amount (Rs.)'],
            data: list
                .map(
                  (e) => [
                    e.entryDate,
                    e.isIncome ? 'Income (+)' : 'Expense (-)',
                    e.category,
                    e.title,
                    '${e.isIncome ? '+' : '-'}${e.amount.round()}',
                  ],
                )
                .toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) async => doc.save());
  }

  Future<void> _openEntrySheet(
    String vibhag,
    bool isGu, {
    HisabEntry? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null ? existing.amount.round().toString() : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String entryType = existing?.entryType ?? 'expense';
    final categories = isGu
        ? ['પ્રસાદ', 'ફૂલ/હાર', 'મંડપ/સાઉન્ડ', 'ડેકોરેશન', 'ભેટ/દાન', 'અન્ય']
        : ['Prasad', 'Flowers', 'Sound/Tent', 'Decoration', 'Donation', 'Other'];
    String category =
        existing != null && categories.contains(existing.category)
            ? existing.category
            : categories.first;
    DateTime pickedDate = existing != null
        ? (DateTime.tryParse(existing.entryDate) ?? DateTime.now())
        : DateTime.now();
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isExp = entryType == 'expense';
            return Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                16,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing != null
                          ? (isGu ? 'હિસાબ સુધારો' : 'Edit Hisab Entry')
                          : (isGu
                              ? 'નવી હિસાબ નોંધ (વિભાગ $vibhag)'
                              : 'New Hisab Entry (Vibhag $vibhag)'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.isDark(ctx)
                            ? AppColors.goldLight
                            : AppColors.primaryMaroon,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Center(
                              child: Text(
                                isGu ? 'ખર્ચ (-)' : 'Expense (-)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isExp
                                      ? Colors.white
                                      : AppColors.primaryMaroon,
                                ),
                              ),
                            ),
                            selected: isExp,
                            selectedColor: AppColors.primaryMaroon,
                            checkmarkColor: Colors.white,
                            onSelected: (_) =>
                                setModalState(() => entryType = 'expense'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceChip(
                            label: Center(
                              child: Text(
                                isGu ? 'આવક / ભેટ (+)' : 'Income (+)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: !isExp
                                      ? Colors.white
                                      : AppColors.royalEmerald,
                                ),
                              ),
                            ),
                            selected: !isExp,
                            selectedColor: AppColors.royalEmerald,
                            checkmarkColor: Colors.white,
                            onSelected: (_) =>
                                setModalState(() => entryType = 'income'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: categories.map((c) {
                        final sel = category == c;
                        return ChoiceChip(
                          label: Text(
                            c,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: sel ? Colors.white : AppColors.textMain(ctx),
                            ),
                          ),
                          selected: sel,
                          selectedColor: _categoryColor(c),
                          checkmarkColor: Colors.white,
                          onSelected: (_) => setModalState(() => category = c),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: isGu ? 'વિગત / શીર્ષક' : 'Title / Purpose',
                        prefixIcon: const Icon(Icons.edit_note_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: isGu ? 'રકમ (₹)' : 'Amount (₹)',
                        prefixIcon: const Icon(Icons.currency_rupee_rounded),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [100, 250, 500, 1000, 2000].map((amt) {
                        return ActionChip(
                          label: Text('+₹$amt'),
                          onPressed: () {
                            final cur =
                                double.tryParse(amountCtrl.text.trim()) ?? 0;
                            amountCtrl.text = (cur + amt).round().toString();
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      decoration: InputDecoration(
                        labelText: isGu
                            ? 'વધારાની નોંધ (વૈકલ્પિક)'
                            : 'Notes (Optional)',
                        prefixIcon: const Icon(Icons.notes_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: pickedDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setModalState(() => pickedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_outlined, size: 17),
                      label: Text(
                        '${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Embossed3DButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final t = titleCtrl.text.trim();
                              final amt =
                                  double.tryParse(amountCtrl.text.trim()) ?? 0;
                              if (t.isEmpty || amt <= 0) return;
                              setModalState(() => saving = true);
                              final dateStr =
                                  '${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}';
                              try {
                                final Map<String, dynamic> payload = {
                                  'vibhag': vibhag,
                                  'entry_type': entryType,
                                  'category': category,
                                  'title': t,
                                  'amount': amt,
                                  'entry_date': dateStr,
                                  'notes': notesCtrl.text.trim(),
                                };
                                if (existing != null) {
                                  await SupabaseConfig.runWithAuthRetry(
                                    () => Supabase.instance.client
                                        .from('mandal_expenses')
                                        .update(payload)
                                        .eq('id', existing.id),
                                  );
                                } else {
                                  payload['created_by'] = Supabase
                                      .instance.client.auth.currentUser?.id;
                                  await SupabaseConfig.runWithAuthRetry(
                                    () => Supabase.instance.client
                                        .from('mandal_expenses')
                                        .insert(payload),
                                  );
                                }
                                if (ctx.mounted) Navigator.pop(ctx);
                                await _loadEntries();
                              } catch (e) {
                                setModalState(() => saving = false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        AppErrorFormatter.format(e, isGu: isGu),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                      child: Text(
                        saving
                            ? (isGu ? 'સેવ થાય છે...' : 'Saving...')
                            : (isGu ? 'હિસાબ સેવ કરો' : 'Save Entry'),
                        style: const TextStyle(
                          color: AppColors.goldLight,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _deleteEntry(HisabEntry item, bool isGu) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'નોંધ કાઢી નાખવી?' : 'Delete Entry?'),
        content: Text('${item.title} (${_formatRupees(item.amount)})'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isGu ? 'રદ કરો' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              isGu ? 'કાઢી નાખો' : 'Delete',
              style: const TextStyle(color: AppColors.errorRed),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await SupabaseConfig.runWithAuthRetry(
        () => Supabase.instance.client
            .from('mandal_expenses')
            .delete()
            .eq('id', item.id),
      );
      await _loadEntries();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorFormatter.format(e, isGu: isGu))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';
    final vibhag = ref.watch(activeVibhagProvider);
    final periodList = _filteredByPeriod(vibhag);
    final list = _filteredAll(vibhag);

    final totalIncome = periodList
        .where((e) => e.isIncome)
        .fold<double>(0, (s, e) => s + e.amount);
    final totalExpense = periodList
        .where((e) => !e.isIncome)
        .fold<double>(0, (s, e) => s + e.amount);
    final balance = totalIncome - totalExpense;
    final totalFlow = totalIncome + totalExpense;
    final incomeRatio = totalFlow > 0 ? (totalIncome / totalFlow) : 0.5;

    final catTotals = <String, double>{};
    for (final e in periodList.where((x) => !x.isIncome)) {
      catTotals[e.category] = (catTotals[e.category] ?? 0) + e.amount;
    }
    final sortedCats = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEntrySheet(vibhag, isGu),
        icon: const Icon(Icons.add_rounded),
        label: Text(isGu ? 'નવી નોંધ' : 'Add Entry'),
      ),
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: isGu ? 'મંડળ હિસાબ ડાયરી' : 'Mandal Hisab Diary',
              actions: [
                GoldMedallionIconButton(
                  icon: Icons.picture_as_pdf_outlined,
                  tooltip: isGu ? 'PDF રિપોર્ટ' : 'Export PDF',
                  onPressed: () => _exportPdf(
                    vibhag: vibhag,
                    list: list,
                    totalIncome: totalIncome,
                    totalExpense: totalExpense,
                    balance: balance,
                  ),
                ),
                const SizedBox(width: 6),
                GoldMedallionIconButton(
                  icon: Icons.share_rounded,
                  tooltip: isGu ? 'WhatsApp પર શેર કરો' : 'Share Summary',
                  onPressed: () {
                    final msg = isGu
                        ? '📒 નંદ કિશોર મંડળ (વિભાગ $vibhag) હિસાબ\n'
                            '➕ કુલ આવક: ${_formatRupees(totalIncome)}\n'
                            '➖ કુલ ખર્ચ: ${_formatRupees(totalExpense)}\n'
                            '💰 બાકી સિલક: ${_formatRupees(balance)}'
                        : '📒 Nand Kishor Mandal (Vibhag $vibhag) Hisab\n'
                            '➕ Income: ${_formatRupees(totalIncome)}\n'
                            '➖ Expense: ${_formatRupees(totalExpense)}\n'
                            '💰 Balance: ${_formatRupees(balance)}';
                    Share.share(msg);
                  },
                ),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadEntries,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
                  children: [
                    const Center(child: VibhagSwitcherPill()),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ChoiceChip(
                          label: Text(
                            isGu ? 'આ મહિનો' : 'This Month',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _period == 'month'
                                  ? Colors.white
                                  : AppColors.textMain(context),
                            ),
                          ),
                          selected: _period == 'month',
                          selectedColor: AppColors.primaryMaroon,
                          checkmarkColor: Colors.white,
                          onSelected: (_) => setState(() => _period = 'month'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            isGu ? 'ગયો મહિનો' : 'Last Month',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _period == 'prev_month'
                                  ? Colors.white
                                  : AppColors.textMain(context),
                            ),
                          ),
                          selected: _period == 'prev_month',
                          selectedColor: AppColors.primaryMaroon,
                          checkmarkColor: Colors.white,
                          onSelected: (_) =>
                              setState(() => _period = 'prev_month'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            isGu ? 'બધા' : 'All',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _period == 'all'
                                  ? Colors.white
                                  : AppColors.textMain(context),
                            ),
                          ),
                          selected: _period == 'all',
                          selectedColor: AppColors.primaryMaroon,
                          checkmarkColor: Colors.white,
                          onSelected: (_) => setState(() => _period = 'all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Royal Maroon-Gold Hero Balance Card
                    Magic3DTiltCard(
                      borderRadius: 22,
                      maxTilt: 0.04,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: AppColors.maroonRoyalGradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: AppColors.goldBright,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryDarkMaroon
                                  .withValues(alpha: 0.28),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Text(
                              isGu ? 'બાકી સિલક (Net Balance)' : 'Net Balance',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.goldLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedCounterText(
                              value: balance.round(),
                              prefix: '₹',
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: incomeRatio.clamp(0.0, 1.0),
                                minHeight: 7,
                                backgroundColor:
                                    AppColors.secondarySaffron.withValues(alpha: 0.85),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFF4ADE80),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          isGu ? '➕ કુલ આવક' : '➕ Income',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFFBBF7D0),
                                          ),
                                        ),
                                        Text(
                                          _formatRupees(totalIncome),
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          isGu ? '➖ કુલ ખર્ચ' : '➖ Expense',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFFFED7AA),
                                          ),
                                        ),
                                        Text(
                                          _formatRupees(totalExpense),
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Category Breakdown Card
                    if (sortedCats.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      RoyalFiligreeCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isGu
                                  ? 'કેટેગરી મુજબ ખર્ચ'
                                  : 'Expense Breakdown by Category',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textMain(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...sortedCats.take(4).map((entry) {
                              final pct = totalExpense > 0
                                  ? (entry.value / totalExpense)
                                  : 0.0;
                              final col = _categoryColor(entry.key);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          entry.key,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textMain(context),
                                          ),
                                        ),
                                        Text(
                                          '${_formatRupees(entry.value)} (${(pct * 100).round()}%)',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: col,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: pct.clamp(0.0, 1.0),
                                        minHeight: 5,
                                        backgroundColor:
                                            col.withValues(alpha: 0.14),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(col),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: isGu
                            ? 'વિગત કે કેટેગરી દ્વારા શોધો...'
                            : 'Search title or category...',
                        prefixIcon: const Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_loading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (_error != null)
                      EmptyStateView(
                        icon: Icons.account_balance_wallet_outlined,
                        message: _error!,
                        actionLabel: isGu ? 'ફરી પ્રયાસ' : 'Retry',
                        onAction: _loadEntries,
                      )
                    else if (list.isEmpty)
                      EmptyStateView(
                        icon: Icons.receipt_long_outlined,
                        message: isGu
                            ? 'હજુ કોઈ હિસાબ નોંધાયેલ નથી'
                            : 'No expense or income entries yet',
                      )
                    else
                      ...list.map((item) {
                        final col = item.isIncome
                            ? AppColors.royalEmerald
                            : _categoryColor(item.category);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: RoyalFiligreeCard(
                            child: ListTile(
                              onTap: () => _openEntrySheet(
                                vibhag,
                                isGu,
                                existing: item,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: col.withValues(alpha: 0.15),
                                child: Icon(
                                  _categoryIcon(item.category),
                                  color: col,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textMain(context),
                                ),
                              ),
                              subtitle: Text(
                                '${item.category} • ${item.entryDate}${item.notes.isNotEmpty ? '\n${item.notes}' : ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textMuted(context),
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${item.isIncome ? '+' : '-'}${_formatRupees(item.amount)}',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: item.isIncome
                                          ? AppColors.royalEmerald
                                          : AppColors.errorRed,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 19,
                                      color: AppColors.textSecondary,
                                    ),
                                    onPressed: () => _deleteEntry(item, isGu),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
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

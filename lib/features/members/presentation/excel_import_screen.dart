import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../data/member_repository.dart';
import '../domain/member_model.dart';

class ExcelImportScreen extends ConsumerStatefulWidget {
  const ExcelImportScreen({super.key});

  @override
  ConsumerState<ExcelImportScreen> createState() => _ExcelImportScreenState();
}

class _ExcelImportScreenState extends ConsumerState<ExcelImportScreen> {
  List<String> _headers = [];
  List<List<String>> _rawRows = [];

  int _nameCol = 0;
  int _mobileCol = 1;
  int _emailCol = 2;
  int _notesCol = -1;

  List<ExcelImportRow> _previewRows = [];
  final _defaultPasswordCtrl = TextEditingController(text: 'Mandal@123');
  bool _isImporting = false;

  @override
  void dispose() {
    _defaultPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickExcelFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    final bytes = file.bytes ??
        (file.path != null ? await File(file.path!).readAsBytes() : null);
    if (bytes == null) return;

    final workbook = xls.Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) return;

    final sheet = workbook.tables.values.first;
    if (sheet.rows.isEmpty) return;

    final headerRow = sheet.rows.first
        .map((c) => c?.value?.toString().trim() ?? '')
        .toList();
    final dataRows = sheet.rows.skip(1).map((row) {
      return row.map((c) => c?.value?.toString().trim() ?? '').toList();
    }).toList();

    setState(() {
      _headers = headerRow;
      _rawRows = dataRows;
      _autoDetectColumns(headerRow);
      _rebuildPreview();
    });
  }

  void _autoDetectColumns(List<String> headers) {
    _nameCol = 0;
    _mobileCol = headers.length > 1 ? 1 : 0;
    _emailCol = headers.length > 2 ? 2 : 0;
    _notesCol = -1;

    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].toLowerCase();
      if (h.contains('name') || h.contains('નામ')) _nameCol = i;
      if (h.contains('mobile') || h.contains('phone') || h.contains('મોબા')) {
        _mobileCol = i;
      }
      if (h.contains('email') || h.contains('mail')) _emailCol = i;
      if (h.contains('note') || h.contains('remark')) _notesCol = i;
    }
  }

  void _rebuildPreview() {
    final existingMembers = ref.read(membersStreamProvider).valueOrNull ?? [];
    final repo = ref.read(memberRepositoryProvider);
    final existingMobiles = existingMembers.map((m) => m.mobileNumber).toSet();
    final existingEmails =
        existingMembers.map((m) => m.email.toLowerCase()).toSet();

    final seenMobiles = <String>{};
    final seenEmails = <String>{};
    final list = <ExcelImportRow>[];

    for (var i = 0; i < _rawRows.length; i++) {
      final row = _rawRows[i];
      String cell(int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';

      final name = cell(_nameCol);
      final mobile = repo.normalizeMobile(cell(_mobileCol));
      final email = cell(_emailCol).toLowerCase();
      final notes = _notesCol >= 0 ? cell(_notesCol) : '';

      final item = ExcelImportRow(
        rowIndex: i + 2,
        fullName: name,
        mobileNumber: mobile,
        email: email,
        notes: notes,
      );
      _validateRow(item, existingMobiles, existingEmails, seenMobiles, seenEmails);
      list.add(item);
    }

    setState(() => _previewRows = list);
  }

  void _validateRow(
    ExcelImportRow item,
    Set<String> existingMobiles,
    Set<String> existingEmails,
    Set<String> seenMobiles,
    Set<String> seenEmails,
  ) {
    item.validationError = null;
    item.isDuplicate = false;

    if (item.fullName.trim().isEmpty) {
      item.validationError = 'Missing name';
    } else if (item.mobileNumber.length < 10) {
      item.validationError = 'Invalid mobile';
    } else if (!item.email.contains('@') || !item.email.contains('.')) {
      item.validationError = 'Invalid email';
    }

    if (existingMobiles.contains(item.mobileNumber) ||
        existingEmails.contains(item.email) ||
        seenMobiles.contains(item.mobileNumber) ||
        seenEmails.contains(item.email)) {
      item.isDuplicate = true;
    } else if (item.validationError == null) {
      seenMobiles.add(item.mobileNumber);
      seenEmails.add(item.email);
    }
  }

  Future<void> _editPreviewRow(ExcelImportRow row, AppLocalizations l10n) async {
    final nameCtrl = TextEditingController(text: row.fullName);
    final mobileCtrl = TextEditingController(text: row.mobileNumber);
    final emailCtrl = TextEditingController(text: row.email);

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n.editRow} #${row.rowIndex}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: l10n.fullName),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: mobileCtrl,
              decoration: InputDecoration(labelText: l10n.mobileNumber),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: emailCtrl,
              decoration: InputDecoration(labelText: l10n.emailLabel),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
            child: Text(l10n.save),
          ),
        ],
      ),
    );

    if (updated == true) {
      final repo = ref.read(memberRepositoryProvider);
      row.fullName = nameCtrl.text.trim();
      row.mobileNumber = repo.normalizeMobile(mobileCtrl.text);
      row.email = emailCtrl.text.trim().toLowerCase();
      // Re-validate against existing members
      final existing = ref.read(membersStreamProvider).valueOrNull ?? [];
      _validateRow(
        row,
        existing.map((m) => m.mobileNumber).toSet(),
        existing.map((m) => m.email.toLowerCase()).toSet(),
        {},
        {},
      );
      setState(() {});
    }
  }

  Future<void> _confirmImport(AppLocalizations l10n) async {
    if (_defaultPasswordCtrl.text.length < 6) return;
    setState(() => _isImporting = true);
    try {
      final summary = await ref.read(memberRepositoryProvider).importMembersBatch(
            rows: _previewRows,
            defaultPassword: _defaultPasswordCtrl.text,
          );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.importSummaryTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${l10n.importedCount}: ${summary.imported}'),
              Text('${l10n.skippedCount}: ${summary.skipped}'),
              Text('${l10n.duplicateCount}: ${summary.duplicate}'),
              Text('${l10n.invalidCount}: ${summary.invalid}'),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Color _statusColor(ImportRowStatus status) {
    switch (status) {
      case ImportRowStatus.valid:
        return AppColors.successGreen;
      case ImportRowStatus.duplicate:
        return AppColors.warningOrange;
      case ImportRowStatus.invalid:
        return AppColors.errorRed;
      case ImportRowStatus.skipped:
        return AppColors.textSecondary;
    }
  }

  String _statusLabel(AppLocalizations l10n, ImportRowStatus status) {
    switch (status) {
      case ImportRowStatus.valid:
        return l10n.rowStatusValid;
      case ImportRowStatus.duplicate:
        return l10n.rowStatusDuplicate;
      case ImportRowStatus.invalid:
        return l10n.rowStatusInvalid;
      case ImportRowStatus.skipped:
        return l10n.rowStatusSkipped;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(title: l10n.excelImport),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  color: AppColors.surfaceCream,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Columns: ${l10n.fullName} | ${l10n.mobileNumber} | ${l10n.emailLabel} | ${l10n.notesLabel}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _pickExcelFile,
                  icon: const Icon(Icons.upload_file),
                  label: Text(l10n.pickExcelFile),
                ),
                if (_headers.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.columnMapping,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _nameCol,
                          decoration: InputDecoration(labelText: l10n.fullName),
                          items: List.generate(
                            _headers.length,
                            (i) => DropdownMenuItem(
                              value: i,
                              child: Text(_headers[i]),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) {
                              _nameCol = v;
                              _rebuildPreview();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _mobileCol,
                          decoration: InputDecoration(labelText: l10n.mobileNumber),
                          items: List.generate(
                            _headers.length,
                            (i) => DropdownMenuItem(
                              value: i,
                              child: Text(_headers[i]),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) {
                              _mobileCol = v;
                              _rebuildPreview();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _defaultPasswordCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.defaultImportPasswordLabel,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_previewRows.isNotEmpty)
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _previewRows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final r = _previewRows[index];
                  final st = r.status;
                  return Card(
                    child: ListTile(
                      title: Text('#${r.rowIndex} • ${r.fullName}'),
                      subtitle: Text('${r.mobileNumber} • ${r.email}'),
                      leading: Chip(
                        label: Text(
                          _statusLabel(l10n, st),
                          style: const TextStyle(color: Colors.white, fontSize: 11),
                        ),
                        backgroundColor: _statusColor(st),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () => _editPreviewRow(r, l10n),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => r.isSkipped = !r.isSkipped),
                            child: Text(
                              r.isSkipped ? l10n.includeRow : l10n.skipRow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_previewRows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton(
                onPressed: _isImporting ? null : () => _confirmImport(l10n),
                child: _isImporting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(l10n.confirmImport),
              ),
            ),
        ],
      ),
    );
  }
}

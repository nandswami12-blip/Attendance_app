import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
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
  int _emailCol = -1;
  int _addressCol = -1;
  int _dobCol = -1;
  int _villageCol = -1;
  int _studyOrJobCol = -1;
  int _studyDetailCol = -1;
  int _photoCol = -1;
  int _notesCol = -1;

  List<ExcelImportRow> _previewRows = [];
  bool _useMobileLast6Password = true;
  final _defaultPasswordCtrl = TextEditingController(text: 'Mandal@123');
  bool _isImporting = false;
  String? _pickedFileName;

  @override
  void dispose() {
    _defaultPasswordCtrl.dispose();
    super.dispose();
  }

  String _formatCellValue(xls.CellValue? val) {
    if (val == null) return '';
    if (val is xls.TextCellValue) {
      return val.value.text?.trim() ?? val.value.toString().trim();
    }
    if (val is xls.IntCellValue) {
      return val.value.toString();
    }
    if (val is xls.DoubleCellValue) {
      final d = val.value;
      if (d == d.truncateToDouble()) {
        return d.toInt().toString();
      }
      return d.toString();
    }
    if (val is xls.DateCellValue) {
      return '${val.day.toString().padLeft(2, '0')}/'
          '${val.month.toString().padLeft(2, '0')}/${val.year}';
    }
    if (val is xls.DateTimeCellValue) {
      return '${val.day.toString().padLeft(2, '0')}/'
          '${val.month.toString().padLeft(2, '0')}/${val.year}';
    }
    return val.toString().trim();
  }

  List<List<String>> _parseCsv(String content) {
    final rows = <List<String>>[];
    final currentRow = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < content.length; i++) {
      final ch = content[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < content.length && content[i + 1] == '"') {
            buf.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          buf.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(buf.toString().trim());
          buf.clear();
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < content.length && content[i + 1] == '\n') {
            i++;
          }
          currentRow.add(buf.toString().trim());
          buf.clear();
          if (currentRow.any((c) => c.isNotEmpty)) {
            rows.add(List<String>.from(currentRow));
          }
          currentRow.clear();
        } else {
          buf.write(ch);
        }
      }
    }
    if (buf.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(buf.toString().trim());
      if (currentRow.any((c) => c.isNotEmpty)) {
        rows.add(List<String>.from(currentRow));
      }
    }
    return rows;
  }

  String _normalizeDrivePhotoUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final match = RegExp(
      r'drive\.google\.com/(?:open\?id=|uc\?[^#]*\bid=|file/d/|thumbnail\?id=)([A-Za-z0-9_-]+)',
    ).firstMatch(trimmed);
    if (match != null) {
      return 'https://drive.google.com/thumbnail?id=${match.group(1)}&sz=w500';
    }
    return trimmed;
  }

  Future<void> _pickExcelFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    final bytes = file.bytes ??
        (file.path != null ? await File(file.path!).readAsBytes() : null);
    if (bytes == null) return;

    List<String> headerRow = [];
    List<List<String>> dataRows = [];

    final ext = (file.extension ?? '').toLowerCase();
    if (ext == 'csv') {
      final parsed = _parseCsv(utf8.decode(bytes, allowMalformed: true));
      if (parsed.isEmpty) return;
      headerRow = parsed.first;
      dataRows = parsed.skip(1).toList();
    } else {
      final workbook = xls.Excel.decodeBytes(bytes);
      if (workbook.tables.isEmpty) return;

      final sheet = workbook.tables.values.first;
      if (sheet.rows.isEmpty) return;

      headerRow =
          sheet.rows.first.map((c) => _formatCellValue(c?.value)).toList();
      dataRows = sheet.rows
          .skip(1)
          .map((row) => row.map((c) => _formatCellValue(c?.value)).toList())
          .where((row) => row.any((cell) => cell.isNotEmpty))
          .toList();
    }

    if (headerRow.isEmpty) return;

    setState(() {
      _pickedFileName = file.name;
      _headers = headerRow;
      _rawRows = dataRows;
      _autoDetectColumns(headerRow);
      _rebuildPreview();
    });
  }

  void _autoDetectColumns(List<String> headers) {
    _nameCol = 0;
    _mobileCol = headers.length > 1 ? 1 : 0;
    _emailCol = -1;
    _addressCol = -1;
    _dobCol = -1;
    _villageCol = -1;
    _studyOrJobCol = -1;
    _studyDetailCol = -1;
    _photoCol = -1;
    _notesCol = -1;

    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].toLowerCase().trim();
      // Check address/village BEFORE name because "સરનામું" contains "નામ".
      if (h.contains('સરનામ') || h.contains('address')) {
        _addressCol = i;
      } else if (h.contains('ગામ') || h.contains('વતન') || h.contains('village')) {
        _villageCol = i;
      } else if (h == 'નામ' || h.contains('full name') || h == 'name' ||
          (h.contains('નામ') && !h.contains('ગામ') && !h.contains('સરનામ'))) {
        _nameCol = i;
      } else if (h.contains('mobile') || h.contains('phone') ||
          h.contains('મોબાઈલ') || h.contains('મોબા')) {
        _mobileCol = i;
      } else if (h.contains('email') || h.contains('mail') || h.contains('ઈમેલ')) {
        _emailCol = i;
      } else if (h.contains('જન્મ') || h.contains('birth') || h.contains('dob')) {
        _dobCol = i;
      } else if (h.contains('અભ્યાસ અથવા જોબ') || h.contains('occupation') ||
          h.contains('job')) {
        _studyOrJobCol = i;
      } else if (h.contains('અભ્યાસમાં') || h.contains('study') ||
          h.contains('standard') || h.contains('course')) {
        _studyDetailCol = i;
      } else if ((h.contains('ફોટો') || h.contains('photo')) &&
          _photoCol == -1) {
        _photoCol = i;
      } else if (h.contains('note') || h.contains('remark') || h.contains('નોંધ')) {
        _notesCol = i;
      }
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
      String cell(int idx) => (idx >= 0 && idx < row.length) ? row[idx].trim() : '';

      final name = cell(_nameCol);
      final mobile = repo.normalizeMobile(cell(_mobileCol));
      final rawEmail = _emailCol >= 0 ? cell(_emailCol).toLowerCase() : '';
      // Google Form responses may omit Email Address; generate a deterministic
      // placeholder login email from mobile so the member account can be created.
      final email = rawEmail.isNotEmpty
          ? rawEmail
          : (mobile.length >= 10 ? '$mobile@loyadham.app' : '');

      final address = _addressCol >= 0 ? cell(_addressCol) : '';
      final dob = _dobCol >= 0 ? cell(_dobCol) : '';
      final photoUrl =
          _photoCol >= 0 ? _normalizeDrivePhotoUrl(cell(_photoCol)) : '';

      final noteParts = <String>[];
      final village = _villageCol >= 0 ? cell(_villageCol) : '';
      final studyOrJob = _studyOrJobCol >= 0 ? cell(_studyOrJobCol) : '';
      final studyDetail = _studyDetailCol >= 0 ? cell(_studyDetailCol) : '';
      final extraNote = _notesCol >= 0 ? cell(_notesCol) : '';
      if (village.isNotEmpty) noteParts.add('ગામ: $village');
      if (studyOrJob.isNotEmpty) noteParts.add(studyOrJob);
      if (studyDetail.isNotEmpty && studyDetail.toLowerCase() != 'na') {
        noteParts.add(studyDetail);
      }
      if (extraNote.isNotEmpty) noteParts.add(extraNote);

      final item = ExcelImportRow(
        rowIndex: i + 2,
        fullName: name,
        mobileNumber: mobile,
        email: email,
        notes: noteParts.join(' | '),
        address: address,
        dateOfBirth: dob,
        photoUrl: photoUrl,
      );
      _validateRow(item, existingMobiles, existingEmails, seenMobiles, seenEmails);
      list.add(item);
    }

    setState(() => _previewRows = list);
  }

  void _revalidateAllRows() {
    final existingMembers = ref.read(membersStreamProvider).valueOrNull ?? [];
    final existingMobiles = existingMembers.map((m) => m.mobileNumber).toSet();
    final existingEmails =
        existingMembers.map((m) => m.email.toLowerCase()).toSet();
    final seenMobiles = <String>{};
    final seenEmails = <String>{};
    for (final row in _previewRows) {
      _validateRow(row, existingMobiles, existingEmails, seenMobiles, seenEmails);
    }
    setState(() {});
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
    final addressCtrl = TextEditingController(text: row.address);
    final dobCtrl = TextEditingController(text: row.dateOfBirth);
    final notesCtrl = TextEditingController(text: row.notes);

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n.editRow} #${row.rowIndex}'),
        content: SingleChildScrollView(
          child: Column(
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
              const SizedBox(height: 10),
              TextField(
                controller: addressCtrl,
                decoration: InputDecoration(labelText: l10n.addressLabel),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dobCtrl,
                decoration: InputDecoration(labelText: l10n.dobLabel),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: InputDecoration(labelText: l10n.notesLabel),
              ),
            ],
          ),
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
      final rawEmail = emailCtrl.text.trim().toLowerCase();
      row.email = rawEmail.isNotEmpty
          ? rawEmail
          : (row.mobileNumber.length >= 10
              ? '${row.mobileNumber}@loyadham.app'
              : '');
      row.address = addressCtrl.text.trim();
      row.dateOfBirth = dobCtrl.text.trim();
      row.notes = notesCtrl.text.trim();
      _revalidateAllRows();
    }
  }

  Future<void> _confirmImport(AppLocalizations l10n) async {
    if (!_useMobileLast6Password && _defaultPasswordCtrl.text.length < 6) {
      final msg = l10n.localeName == 'gu'
          ? 'ડિફોલ્ટ પાસવર્ડ ઓછામાં ઓછા 6 અક્ષરોનો હોવો જોઈએ.'
          : 'Default password must be at least 6 characters.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
      return;
    }
    setState(() => _isImporting = true);
    try {
      final summary = await ref.read(memberRepositoryProvider).importMembersBatch(
            rows: _previewRows,
            defaultPassword: _useMobileLast6Password
                ? 'AUTO_MOBILE_LAST6'
                : _defaultPasswordCtrl.text,
            vibhag: ref.read(activeVibhagProvider),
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
              if (summary.errors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  summary.errors.take(5).join('\n'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.errorRed,
                  ),
                ),
              ],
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Import failed: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _syncExistingFromExcel(AppLocalizations l10n) async {
    setState(() => _isImporting = true);
    try {
      final result = await ref
          .read(memberRepositoryProvider)
          .syncExistingMembersFromExcel(rows: _previewRows);
      if (!mounted) return;
      final updated = (result['updatedCount'] as num?)?.toInt() ?? 0;
      final notFound = (result['notFoundCount'] as num?)?.toInt() ?? 0;
      final errors = (result['errors'] as List?)?.map((e) => '$e').toList() ?? [];
      final isGu = l10n.localeName == 'gu';

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isGu ? 'સભ્યોની માહિતી અપડેટ થઈ' : 'Members Updated'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isGu
                  ? 'અપડેટ થયેલા સભ્યો: $updated'
                  : 'Updated members: $updated'),
              Text(isGu
                  ? 'ન મળેલા સભ્યો: $notFound'
                  : 'Not found in DB: $notFound'),
              if (errors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  errors.take(5).join('\n'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.errorRed,
                  ),
                ),
              ],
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Update failed: $e'),
          backgroundColor: AppColors.errorRed,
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

  Widget _buildColumnDropdown({
    required String label,
    required int value,
    required ValueChanged<int?> onChanged,
    bool allowNone = true,
  }) {
    final safeValue = (value >= -1 && value < _headers.length) ? value : -1;
    final items = <DropdownMenuItem<int>>[
      if (allowNone)
        const DropdownMenuItem<int>(value: -1, child: Text('— None —')),
      ...List.generate(
        _headers.length,
        (i) => DropdownMenuItem<int>(
          value: i,
          child: Text(
            _headers[i].isEmpty ? 'Column ${i + 1}' : _headers[i],
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    ];
    return DropdownButtonFormField<int>(
      value: (!allowNone && safeValue < 0 && _headers.isNotEmpty) ? 0 : safeValue,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: items,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final validCount =
        _previewRows.where((r) => r.status == ImportRowStatus.valid).length;
    final duplicateCount =
        _previewRows.where((r) => r.status == ImportRowStatus.duplicate).length;
    final isGu = l10n.localeName == 'gu';

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(title: l10n.excelImport),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: VibhagSwitcherPill(),
                ),
                const SizedBox(height: 10),
                Card(
                  color: AppColors.surfaceCream,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Supports Excel (.xlsx, .xls) & Google Form (.csv) with English/Gujarati headers: '
                      'નામ, મોબાઈલ નંબર, Email, સરનામું, જન્મ તારીખ, ગામ, અભ્યાસ/જોબ, ફોટો',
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
                  label: Text(
                    _pickedFileName == null
                        ? l10n.pickExcelFile
                        : '${l10n.pickExcelFile} ($_pickedFileName)',
                  ),
                ),
                if (_headers.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ExpansionTile(
                    initiallyExpanded: false,
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      '${l10n.columnMapping} (${_rawRows.length} rows, $validCount valid)',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    children: [
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _buildColumnDropdown(
                              label: l10n.fullName,
                              value: _nameCol,
                              allowNone: false,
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
                            child: _buildColumnDropdown(
                              label: l10n.mobileNumber,
                              value: _mobileCol,
                              allowNone: false,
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
                      Row(
                        children: [
                          Expanded(
                            child: _buildColumnDropdown(
                              label: l10n.emailLabel,
                              value: _emailCol,
                              onChanged: (v) {
                                if (v != null) {
                                  _emailCol = v;
                                  _rebuildPreview();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildColumnDropdown(
                              label: l10n.dobLabel,
                              value: _dobCol,
                              onChanged: (v) {
                                if (v != null) {
                                  _dobCol = v;
                                  _rebuildPreview();
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildColumnDropdown(
                              label: l10n.addressLabel,
                              value: _addressCol,
                              onChanged: (v) {
                                if (v != null) {
                                  _addressCol = v;
                                  _rebuildPreview();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildColumnDropdown(
                              label: l10n.notesLabel,
                              value: _notesCol,
                              onChanged: (v) {
                                if (v != null) {
                                  _notesCol = v;
                                  _rebuildPreview();
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isGu
                          ? 'દરેક સભ્યનો ડિફોલ્ટ પાસવર્ડ: મોબાઈલના છેલ્લા 6 અંક'
                          : 'Default password: Last 6 digits of mobile number',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    value: _useMobileLast6Password,
                    onChanged: (v) =>
                        setState(() => _useMobileLast6Password = v),
                  ),
                  if (!_useMobileLast6Password) ...[
                    const SizedBox(height: 6),
                    TextField(
                      controller: _defaultPasswordCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.defaultImportPasswordLabel,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ..._previewRows.map((r) {
                    final st = r.status;
                    final extra = [
                      if (r.validationError != null) r.validationError!,
                      if (r.address.isNotEmpty) r.address,
                      if (r.dateOfBirth.isNotEmpty) 'DOB: ${r.dateOfBirth}',
                      if (r.notes.isNotEmpty) r.notes,
                    ].join(' • ');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: TranslatedText(
                            r.fullName,
                            isPersonName: true,
                            prefix: '#${r.rowIndex} • ',
                          ),
                          subtitle: Text(
                            '${r.mobileNumber} • ${r.email}'
                            '${extra.isNotEmpty ? '\n$extra' : ''}',
                          ),
                          isThreeLine: extra.isNotEmpty,
                          leading: Chip(
                            label: Text(
                              _statusLabel(l10n, st),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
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
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          if (_previewRows.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (duplicateCount > 0) ...[
                      OutlinedButton.icon(
                        onPressed: _isImporting
                            ? null
                            : () => _syncExistingFromExcel(l10n),
                        icon: const Icon(Icons.sync),
                        label: Text(
                          isGu
                              ? 'પહેલાથી ઉમેરેલા સભ્યોના નામ/સરનામું અપડેટ કરો ($duplicateCount)'
                              : 'Fix/Update Existing Members ($duplicateCount)',
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    ElevatedButton(
                      onPressed: (_isImporting || validCount == 0)
                          ? null
                          : () => _confirmImport(l10n),
                      child: _isImporting
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text('${l10n.confirmImport} ($validCount)'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

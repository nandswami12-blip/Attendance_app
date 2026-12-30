import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../events/domain/event_model.dart';
import '../../members/domain/member_model.dart';

enum ReportModeFilter { all, onlineOnly, offlineOnly }

class AttendanceQueryScope {
  final String? eventId;
  final String? memberId;
  final DateTime? startDate;
  final DateTime? endDate;

  const AttendanceQueryScope({
    this.eventId,
    this.memberId,
    this.startDate,
    this.endDate,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AttendanceQueryScope &&
          eventId == other.eventId &&
          memberId == other.memberId &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode => Object.hash(eventId, memberId, startDate, endDate);
}

final scopedAttendanceProvider = FutureProvider.autoDispose
    .family<List<AttendanceRecord>, AttendanceQueryScope>((ref, scope) {
  return ref.watch(attendanceRepositoryProvider).fetchScopedAttendance(
        eventId: scope.eventId,
        memberId: scope.memberId,
        startDate: scope.startDate,
        endDate: scope.endDate,
      );
});

class EventReportRow {
  final MandalEvent event;
  final int total;
  final int present;
  final int online;
  final int offline;
  final int absent;
  final int leave;

  const EventReportRow({
    required this.event,
    required this.total,
    required this.present,
    required this.online,
    required this.offline,
    required this.absent,
    required this.leave,
  });

  double get percentage => total == 0 ? 0 : (present / total) * 100;
}

class MemberReportRow {
  final Member member;
  final int totalEvents;
  final int present;
  final int online;
  final int offline;
  final int absent;
  final int leave;

  const MemberReportRow({
    required this.member,
    required this.totalEvents,
    required this.present,
    required this.online,
    required this.offline,
    required this.absent,
    required this.leave,
  });

  double get percentage => totalEvents == 0 ? 0 : (present / totalEvents) * 100;
}

class ReportService {
  static List<EventReportRow> buildEventReport({
    required List<MandalEvent> events,
    required List<AttendanceRecord> records,
    DateTime? startDate,
    DateTime? endDate,
    String? eventId,
    String? memberId,
    ReportModeFilter modeFilter = ReportModeFilter.all,
  }) {
    final filteredEvents = events.where((e) {
      if (eventId != null && eventId.isNotEmpty && e.id != eventId) {
        return false;
      }
      final d = DateTime.tryParse(e.date);
      if (d == null) return true;
      if (startDate != null && d.isBefore(startDate)) return false;
      if (endDate != null && d.isAfter(endDate)) return false;
      return true;
    }).toList();

    final rows = filteredEvents.map((e) {
      final evRecs = records.where((r) {
        if (r.eventId != e.id) return false;
        if (memberId != null && memberId.isNotEmpty && r.memberId != memberId) {
          return false;
        }
        return true;
      }).toList();
      final present =
          evRecs.where((r) => r.status == AttendanceStatus.present).length;
      final online = evRecs
          .where((r) =>
              r.status == AttendanceStatus.present &&
              r.attendanceType == AttendanceType.online)
          .length;
      final offline = evRecs
          .where((r) =>
              r.status == AttendanceStatus.present &&
              r.attendanceType == AttendanceType.offline)
          .length;
      final absent =
          evRecs.where((r) => r.status == AttendanceStatus.absent).length;
      final leave =
          evRecs.where((r) => r.status == AttendanceStatus.leave).length;

      return EventReportRow(
        event: e,
        total: evRecs.length,
        present: present,
        online: online,
        offline: offline,
        absent: absent,
        leave: leave,
      );
    }).where((row) {
      if (modeFilter == ReportModeFilter.onlineOnly) return row.online > 0;
      if (modeFilter == ReportModeFilter.offlineOnly) return row.offline > 0;
      return true;
    }).toList();

    return rows;
  }

  static List<MemberReportRow> buildMemberReport({
    required List<Member> members,
    required List<AttendanceRecord> records,
    DateTime? startDate,
    DateTime? endDate,
    String? eventId,
    String? memberId,
    ReportModeFilter modeFilter = ReportModeFilter.all,
  }) {
    final filteredMembers = (memberId != null && memberId.isNotEmpty)
        ? members.where((m) => m.id == memberId).toList()
        : members;

    final filteredRecords = records.where((r) {
      if (eventId != null && eventId.isNotEmpty && r.eventId != eventId) {
        return false;
      }
      final d = DateTime.tryParse(r.eventDate);
      if (d == null) return true;
      if (startDate != null && d.isBefore(startDate)) return false;
      if (endDate != null && d.isAfter(endDate)) return false;
      return true;
    }).toList();

    return filteredMembers.map((m) {
      final mRecs = filteredRecords.where((r) => r.memberId == m.id).toList();
      final present =
          mRecs.where((r) => r.status == AttendanceStatus.present).length;
      final online = mRecs
          .where((r) =>
              r.status == AttendanceStatus.present &&
              r.attendanceType == AttendanceType.online)
          .length;
      final offline = mRecs
          .where((r) =>
              r.status == AttendanceStatus.present &&
              r.attendanceType == AttendanceType.offline)
          .length;
      final absent =
          mRecs.where((r) => r.status == AttendanceStatus.absent).length;
      final leave =
          mRecs.where((r) => r.status == AttendanceStatus.leave).length;

      return MemberReportRow(
        member: m,
        totalEvents: mRecs.length,
        present: present,
        online: online,
        offline: offline,
        absent: absent,
        leave: leave,
      );
    }).where((row) {
      if (modeFilter == ReportModeFilter.onlineOnly) return row.online > 0;
      if (modeFilter == ReportModeFilter.offlineOnly) return row.offline > 0;
      return true;
    }).toList();
  }

  static Future<pw.Font?> _loadGujaratiFont() async {
    try {
      final data =
          await rootBundle.load('assets/fonts/NotoSansGujarati-Regular.ttf');
      return pw.Font.ttf(data);
    } catch (_) {
      try {
        return await PdfGoogleFonts.notoSansGujaratiRegular();
      } catch (_) {
        return null;
      }
    }
  }

  static Future<void> exportPdf({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required String fileName,
  }) async {
    final guFont = await _loadGujaratiFont();
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        theme: guFont != null ? pw.ThemeData.withFont(base: guFont) : null,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              'NAND KISHOR MANDAL LOYADHAM — $title',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
          ),
        ],
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName.pdf');
    await file.writeAsBytes(await pdf.save());
    await Share.shareXFiles([XFile(file.path)], text: title);
  }

  static Future<void> previewPdf({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
  }) async {
    final guFont = await _loadGujaratiFont();
    await Printing.layoutPdf(
      name: '$title.pdf',
      onLayout: (format) async {
        final pdf = pw.Document();
        pdf.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4.landscape,
            theme: guFont != null ? pw.ThemeData.withFont(base: guFont) : null,
            build: (context) => [
              pw.Header(
                level: 0,
                child: pw.Text(
                  'NAND KISHOR MANDAL LOYADHAM — $title',
                  style: pw.TextStyle(
                      fontSize: 16, fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.TableHelper.fromTextArray(headers: headers, data: rows),
            ],
          ),
        );
        return pdf.save();
      },
    );
  }

  static Future<void> exportExcel({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required String fileName,
  }) async {
    final excel = xls.Excel.createExcel();
    final sheet = excel['Report'];
    sheet.appendRow(headers.map(xls.TextCellValue.new).toList());
    for (final r in rows) {
      sheet.appendRow(r.map(xls.TextCellValue.new).toList());
    }

    final bytes = excel.save();
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName.xlsx');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path)], text: title);
  }

  static Future<void> exportCsv({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required String fileName,
  }) async {
    String escape(String s) => '"${s.replaceAll('"', '""')}"';
    final buffer = StringBuffer('\uFEFF'); // UTF-8 BOM for Gujarati in Excel
    buffer.writeln(headers.map(escape).join(','));
    for (final r in rows) {
      buffer.writeln(r.map(escape).join(','));
    }

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName.csv');
    await file.writeAsBytes(utf8.encode(buffer.toString()));
    await Share.shareXFiles([XFile(file.path)], text: title);
  }

  /// Generates a royal Maroon-and-Gold Appreciation Certificate PDF for a
  /// top-attending member and shares it in one tap.
  static Future<void> exportCertificatePdf({
    required Member member,
    required int presentCount,
    required int totalEvents,
    required double percentage,
    required String periodLabel,
    required int rank,
    required bool isGu,
  }) async {
    final guFont = await _loadGujaratiFont();
    final pdf = pw.Document();
    final maroon = PdfColor.fromInt(0xFF6B1D1D);
    final gold = PdfColor.fromInt(0xFFD4AF37);
    final cream = PdfColor.fromInt(0xFFFFF8EB);
    final darkInk = PdfColor.fromInt(0xFF2B1810);

    final now = DateTime.now();
    final issueDate =
        '${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}-${now.year}';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        theme: guFont != null ? pw.ThemeData.withFont(base: guFont) : null,
        build: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            color: cream,
            border: pw.Border.all(color: maroon, width: 4),
          ),
          padding: const pw.EdgeInsets.all(10),
          child: pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: gold, width: 2),
            ),
            padding: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 24),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  children: [
                    pw.Text(
                      '|| JAY SWAMINARAYAN ||',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: maroon,
                        letterSpacing: 1.5,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      isGu
                          ? 'નંદ કિશોર મંડળ લોયાધામ'
                          : 'NAND KISHOR MANDAL LOYADHAM',
                      style: pw.TextStyle(
                        fontSize: 24,
                        fontWeight: pw.FontWeight.bold,
                        color: maroon,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 6,
                      ),
                      decoration: pw.BoxDecoration(
                        color: maroon,
                        borderRadius: pw.BorderRadius.circular(20),
                        border: pw.Border.all(color: gold, width: 1.2),
                      ),
                      child: pw.Text(
                        isGu
                            ? 'સન્માન પ્રમાણપત્ર — નિયમિત સત્સંગ હાજરી'
                            : 'CERTIFICATE OF APPRECIATION',
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: cream,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      isGu
                          ? 'આ પ્રમાણપત્ર સપ્રેમ અર્પણ કરવામાં આવે છે કે'
                          : 'This certificate is proudly presented to',
                      style: pw.TextStyle(fontSize: 13, color: darkInk),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Text(
                      member.fullName,
                      style: pw.TextStyle(
                        fontSize: 28,
                        fontWeight: pw.FontWeight.bold,
                        color: maroon,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      isGu
                          ? 'સભ્ય નં. #${member.memberNumber}  •  વિભાગ ${member.vibhag}  •  ક્રમાંક #$rank'
                          : 'Member #${member.memberNumber}  •  Vibhag ${member.vibhag}  •  Rank #$rank',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: darkInk,
                      ),
                    ),
                    pw.SizedBox(height: 12),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 10,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        border: pw.Border.all(color: gold, width: 1.5),
                        borderRadius: pw.BorderRadius.circular(10),
                      ),
                      child: pw.Text(
                        isGu
                            ? '$periodLabel દરમિયાન $totalEvents માંથી $presentCount સભામાં હાજરી (${percentage.toStringAsFixed(1)}%)'
                            : 'Attended $presentCount out of $totalEvents events (${percentage.toStringAsFixed(1)}%) — $periodLabel',
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: maroon,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          isGu ? 'તારીખ: $issueDate' : 'Date: $issueDate',
                          style: pw.TextStyle(fontSize: 11, color: darkInk),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          isGu ? 'લોયાધામ મંડળ' : 'Loyadham Mandal',
                          style: pw.TextStyle(fontSize: 10, color: darkInk),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(width: 150, height: 1, color: maroon),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          isGu
                              ? 'મંડળ સંચાલક / મુખ્ય એડમિન'
                              : 'Mandal Coordinator / Main Admin',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: maroon,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final dir = await getTemporaryDirectory();
    final safeName = member.fullName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final file = File('${dir.path}/Certificate_${member.memberNumber}_$safeName.pdf');
    await file.writeAsBytes(await pdf.save());
    await Share.shareXFiles(
      [XFile(file.path)],
      text: isGu
          ? '${member.fullName} — નિયમિત હાજરી સન્માન પ્રમાણપત્ર'
          : '${member.fullName} — Attendance Appreciation Certificate',
    );
  }
}

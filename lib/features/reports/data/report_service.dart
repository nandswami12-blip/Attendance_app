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
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../events/domain/event_model.dart';
import '../../members/domain/member_model.dart';

final allAttendanceStreamProvider =
    StreamProvider<List<AttendanceRecord>>((ref) {
  if (!SupabaseConfig.isConfigured) return Stream.value([]);
  return Supabase.instance.client
      .from('attendance')
      .stream(primaryKey: ['id'])
      .map((rows) => rows.map(AttendanceRecord.fromMap).toList());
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
  }) {
    final filteredEvents = events.where((e) {
      final d = DateTime.tryParse(e.date);
      if (d == null) return true;
      if (startDate != null && d.isBefore(startDate)) return false;
      if (endDate != null && d.isAfter(endDate)) return false;
      return true;
    }).toList();

    return filteredEvents.map((e) {
      final evRecs = records.where((r) => r.eventId == e.id).toList();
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
        present: online + offline,
        online: online,
        offline: offline,
        absent: absent,
        leave: leave,
      );
    }).toList();
  }

  static List<MemberReportRow> buildMemberReport({
    required List<Member> members,
    required List<AttendanceRecord> records,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    final filteredRecords = records.where((r) {
      final d = DateTime.tryParse(r.eventDate);
      if (d == null) return true;
      if (startDate != null && d.isBefore(startDate)) return false;
      if (endDate != null && d.isAfter(endDate)) return false;
      return true;
    }).toList();

    return members.map((m) {
      final mRecs = filteredRecords.where((r) => r.memberId == m.id).toList();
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
        present: online + offline,
        online: online,
        offline: offline,
        absent: absent,
        leave: leave,
      );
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
}

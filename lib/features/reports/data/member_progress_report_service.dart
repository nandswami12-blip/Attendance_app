import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../members/domain/member_model.dart';

class MemberProgressStats {
  final int totalEvents;
  final int presentCount;
  final int absentCount;
  final int leaveCount;
  final int niyamDaysThisMonth;
  final int sevaCount;

  const MemberProgressStats({
    required this.totalEvents,
    required this.presentCount,
    required this.absentCount,
    required this.leaveCount,
    required this.niyamDaysThisMonth,
    required this.sevaCount,
  });

  int get attendancePct =>
      totalEvents == 0 ? 0 : ((presentCount / totalEvents) * 100).round();
}

class MemberProgressReportService {
  MemberProgressReportService._();

  static Future<MemberProgressStats> fetchStats(String memberId) async {
    int totalEvents = 0;
    int present = 0;
    int absent = 0;
    int leave = 0;
    int niyamDays = 0;
    int sevaCount = 0;

    if (!SupabaseConfig.isConfigured) {
      return const MemberProgressStats(
        totalEvents: 0,
        presentCount: 0,
        absentCount: 0,
        leaveCount: 0,
        niyamDaysThisMonth: 0,
        sevaCount: 0,
      );
    }

    final client = Supabase.instance.client;

    try {
      final attRows = await SupabaseConfig.runWithAuthRetry(
        () => client
            .from('attendance')
            .select('status')
            .eq('member_id', memberId),
      );
      for (final raw in (attRows as List<dynamic>)) {
        final st = (raw as Map)['status']?.toString() ?? '';
        totalEvents++;
        if (st == 'present') {
          present++;
        } else if (st == 'leave') {
          leave++;
        } else if (st == 'absent') {
          absent++;
        }
      }
    } catch (_) {}

    try {
      final now = DateTime.now();
      final monthStart = DateFormat('yyyy-MM-01').format(now);
      final niyamRows = await SupabaseConfig.runWithAuthRetry(
        () => client
            .from('member_niyam_logs')
            .select('log_date, completed_keys')
            .eq('member_id', memberId)
            .gte('log_date', monthStart),
      );
      for (final raw in (niyamRows as List<dynamic>)) {
        final keys = (raw as Map)['completed_keys'] as List<dynamic>? ?? const [];
        if (keys.isNotEmpty) niyamDays++;
      }
    } catch (_) {}

    try {
      final sevaRows = await SupabaseConfig.runWithAuthRetry(
        () => client
            .from('seva_duties')
            .select('id')
            .eq('assigned_member_id', memberId),
      );
      sevaCount = (sevaRows as List<dynamic>).length;
    } catch (_) {}

    return MemberProgressStats(
      totalEvents: totalEvents,
      presentCount: present,
      absentCount: absent,
      leaveCount: leave,
      niyamDaysThisMonth: niyamDays,
      sevaCount: sevaCount,
    );
  }

  static Future<void> shareWhatsAppText({
    required Member member,
    required MemberProgressStats stats,
    required bool isGu,
  }) async {
    final monthLabel = DateFormat('MMMM yyyy').format(DateTime.now());
    final displayName = isGu
        ? DataTranslationService(await SharedPreferences.getInstance())
            .translateOrQueue(member.fullName, 'gu', isPersonName: true)
        : member.fullName;

    final text = isGu
        ? '''🙏 *નંદ કિશોર મંડળ લોયાધામ* 🙏
📊 *સભ્ય પ્રગતિ કાર્ડ ($monthLabel)*

👤 *સભ્ય:* #${member.memberNumber} $displayName
🏛️ *વિભાગ:* ${member.vibhag}

📅 *હાજરી સારાંશ:*
• કુલ સભા: ${stats.totalEvents}
• હાજર: ${stats.presentCount} (${stats.attendancePct}%)
• ગેરહાજર: ${stats.absentCount} | રજા: ${stats.leaveCount}

📖 *આ મહિનાની નિયમ ડાયરી:* ${stats.niyamDaysThisMonth} દિવસ ભરેલ
🪔 *કુલ સેવા:* ${stats.sevaCount}

|| જય સ્વામિનારાયણ ||'''
        : '''🙏 *Nand Kishor Mandal Loyadham* 🙏
📊 *Member Progress Card ($monthLabel)*

👤 *Member:* #${member.memberNumber} ${member.fullName}
🏛️ *Vibhag:* ${member.vibhag}

📅 *Attendance Summary:*
• Total Events: ${stats.totalEvents}
• Present: ${stats.presentCount} (${stats.attendancePct}%)
• Absent: ${stats.absentCount} | Leave: ${stats.leaveCount}

📖 *Niyam Diary (This Month):* ${stats.niyamDaysThisMonth} days
🪔 *Seva Duties:* ${stats.sevaCount}

|| Jay Swaminarayan ||''';

    await Share.share(text);
  }

  static Future<void> sharePdfCard({
    required Member member,
    required MemberProgressStats stats,
  }) async {
    final monthLabel = DateFormat('MMMM yyyy').format(DateTime.now());
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(18),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#7A1C1C'),
                borderRadius: pw.BorderRadius.circular(10),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'NAND KISHOR MANDAL LOYADHAM',
                    style: pw.TextStyle(
                      color: PdfColor.fromHex('#F6D365'),
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Member Progress Card - $monthLabel',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              '#${member.memberNumber}  ${member.fullName}',
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Vibhag: ${member.vibhag}   |   Mobile: ${member.mobileNumber}',
              style: const pw.TextStyle(
                fontSize: 11,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(height: 18),
            pw.TableHelper.fromTextArray(
              headers: ['Metric', 'Value'],
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#7A1C1C'),
              ),
              cellPadding: const pw.EdgeInsets.all(10),
              data: [
                ['Total Events', '${stats.totalEvents}'],
                ['Present', '${stats.presentCount} (${stats.attendancePct}%)'],
                ['Absent', '${stats.absentCount}'],
                ['Leave', '${stats.leaveCount}'],
                ['Niyam Diary Days (This Month)', '${stats.niyamDaysThisMonth}'],
                ['Total Seva Duties', '${stats.sevaCount}'],
              ],
            ),
            pw.Spacer(),
            pw.Divider(),
            pw.Text(
              'Generated on ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
              style: const pw.TextStyle(
                fontSize: 9.5,
                color: PdfColors.grey600,
              ),
            ),
          ],
        ),
      ),
    );

    final bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'progress_${member.memberNumber}_${DateFormat('yyyyMM').format(DateTime.now())}.pdf',
    );
  }

  static Future<void> showProgressSheet(
    BuildContext context, {
    required Member member,
    required bool isGu,
  }) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    final stats = await fetchStats(member.id);
    if (!context.mounted) return;
    Navigator.of(context).pop();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.assessment_rounded,
                  color: AppColors.primaryMaroon,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TranslatedText(
                    member.fullName,
                    isPersonName: true,
                    prefix: '#${member.memberNumber} ',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMain(ctx),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _StatChip(
                  label: isGu ? 'હાજરી' : 'Attendance',
                  value: '${stats.presentCount}/${stats.totalEvents} (${stats.attendancePct}%)',
                  color: AppColors.royalEmerald,
                ),
                _StatChip(
                  label: isGu ? 'નિયમ (આ મહિનો)' : 'Niyam (Month)',
                  value: isGu
                      ? '${stats.niyamDaysThisMonth} દિવસ'
                      : '${stats.niyamDaysThisMonth} days',
                  color: AppColors.goldDeep,
                ),
                _StatChip(
                  label: isGu ? 'સેવા' : 'Seva',
                  value: '${stats.sevaCount}',
                  color: AppColors.primaryMaroon,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await shareWhatsAppText(
                        member: member,
                        stats: stats,
                        isGu: isGu,
                      );
                    },
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(isGu ? 'WhatsApp / શેર' : 'Share Text'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await sharePdfCard(member: member, stats: stats);
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: Text(isGu ? 'PDF ડાઉનલોડ' : 'Export PDF'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textMuted(context),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:nand_kishor_mandal_loyadham/features/attendance/domain/attendance_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/communication/domain/communication_models.dart';
import 'package:nand_kishor_mandal_loyadham/features/events/domain/event_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/reports/data/report_service.dart';

void main() {
  group('ReportService', () {
    test('calculates online, offline, absent, leave and percentage accurately', () {
      const event = MandalEvent(
        id: 'ev1',
        name: 'Satsang Sabha',
        date: '2026-12-10',
        time: '07:00 PM',
        venue: 'Mandir Hall',
        description: '',
        status: EventStatus.completed,
        attendanceStatus: EventAttendanceStatus.completed,
        createdBy: 'admin1',
      );

      final records = [
        const AttendanceRecord(
          id: 'ev1_m1',
          eventId: 'ev1',
          eventName: 'Satsang Sabha',
          eventDate: '2026-12-10',
          memberId: 'm1',
          memberNumber: 1,
          memberName: 'Member 1',
          status: AttendanceStatus.present,
          attendanceType: AttendanceType.online,
          markedBy: 'admin1',
        ),
        const AttendanceRecord(
          id: 'ev1_m2',
          eventId: 'ev1',
          eventName: 'Satsang Sabha',
          eventDate: '2026-12-10',
          memberId: 'm2',
          memberNumber: 2,
          memberName: 'Member 2',
          status: AttendanceStatus.present,
          attendanceType: AttendanceType.offline,
          markedBy: 'admin1',
        ),
        const AttendanceRecord(
          id: 'ev1_m3',
          eventId: 'ev1',
          eventName: 'Satsang Sabha',
          eventDate: '2026-12-10',
          memberId: 'm3',
          memberNumber: 3,
          memberName: 'Member 3',
          status: AttendanceStatus.absent,
          markedBy: 'admin1',
        ),
        const AttendanceRecord(
          id: 'ev1_m4',
          eventId: 'ev1',
          eventName: 'Satsang Sabha',
          eventDate: '2026-12-10',
          memberId: 'm4',
          memberNumber: 4,
          memberName: 'Member 4',
          status: AttendanceStatus.leave,
          markedBy: 'admin1',
        ),
      ];

      final rows = ReportService.buildEventReport(
        events: [event],
        records: records,
      );

      expect(rows.length, 1);
      expect(rows.first.total, 4);
      expect(rows.first.present, 2);
      expect(rows.first.online, 1);
      expect(rows.first.offline, 1);
      expect(rows.first.absent, 1);
      expect(rows.first.leave, 1);
      expect(rows.first.percentage, 50.0);
    });
  });

  group('ReminderTemplateType', () {
    test('builds English and Gujarati reminder messages', () {
      const event = MandalEvent(
        id: 'ev1',
        name: 'Sabha',
        date: '2026-12-15',
        time: '07:00 PM',
        venue: 'Loyadham',
        description: '',
        status: EventStatus.planned,
        attendanceStatus: EventAttendanceStatus.notStarted,
        createdBy: 'admin1',
      );

      final en = ReminderTemplateType.reminder.buildMessage(
        event: event,
        memberName: 'Ramesh',
        languageCode: 'en',
      );
      final gu = ReminderTemplateType.reminder.buildMessage(
        event: event,
        memberName: 'રમેશ',
        languageCode: 'gu',
      );

      expect(en, contains('Sabha'));
      expect(en, contains('Ramesh'));
      expect(gu, contains('રિમાઇન્ડર'));
      expect(gu, contains('રમેશ'));
    });
  });
}

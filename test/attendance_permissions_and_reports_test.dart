import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:nand_kishor_mandal_loyadham/core/models/app_user.dart';
import 'package:nand_kishor_mandal_loyadham/core/router/app_router.dart';
import 'package:nand_kishor_mandal_loyadham/features/attendance/domain/attendance_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/events/data/event_repository.dart';
import 'package:nand_kishor_mandal_loyadham/features/events/domain/event_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/members/data/member_repository.dart';
import 'package:nand_kishor_mandal_loyadham/features/members/domain/member_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/reports/data/report_service.dart';
import 'package:nand_kishor_mandal_loyadham/features/reports/presentation/attendance_dashboard_screen.dart';

void main() {
  group('Attendance & Reports Route Guards (resolveRouteRedirect)', () {
    const mainAdmin = AppUser(
      uid: 'ma1',
      role: UserRole.mainAdmin,
      name: 'Main Admin',
      mobileNumber: '9000000001',
      email: 'ma@example.com',
      status: 'active',
    );

    const authorizedCoAdmin = AppUser(
      uid: 'ca1',
      role: UserRole.coAdmin,
      name: 'Authorized Co-Admin',
      mobileNumber: '9000000002',
      email: 'ca1@example.com',
      status: 'active',
      permissions: CoAdminPermissions(
        canTakeAttendance: true,
        canViewReports: true,
      ),
    );

    const unauthorizedCoAdmin = AppUser(
      uid: 'ca2',
      role: UserRole.coAdmin,
      name: 'Unauthorized Co-Admin',
      mobileNumber: '9000000003',
      email: 'ca2@example.com',
      status: 'active',
      permissions: CoAdminPermissions(
        canTakeAttendance: false,
        canViewReports: false,
      ),
    );

    const memberUser = AppUser(
      uid: 'mem1',
      role: UserRole.member,
      memberId: 'm1',
      name: 'Member One',
      mobileNumber: '9000000004',
      email: 'm1@example.com',
      status: 'active',
    );

    test('Main Admin can access all attendance and report routes', () {
      expect(resolveRouteRedirect('/attendance', mainAdmin), isNull);
      expect(resolveRouteRedirect('/events/ev1/attendance', mainAdmin), isNull);
      expect(resolveRouteRedirect('/reports', mainAdmin), isNull);
      expect(resolveRouteRedirect('/attendance-dashboard', mainAdmin), isNull);
      expect(resolveRouteRedirect('/members/m1/attendance', mainAdmin), isNull);
    });

    test('Authorized Co-Admin can access permitted attendance and report routes', () {
      expect(resolveRouteRedirect('/attendance', authorizedCoAdmin), isNull);
      expect(resolveRouteRedirect('/events/ev1/attendance', authorizedCoAdmin), isNull);
      expect(resolveRouteRedirect('/reports', authorizedCoAdmin), isNull);
      expect(resolveRouteRedirect('/attendance-dashboard', authorizedCoAdmin), isNull);
      expect(resolveRouteRedirect('/members/m1/attendance', authorizedCoAdmin), isNull);
    });

    test('Unauthorized Co-Admin is redirected away from attendance and reports', () {
      expect(resolveRouteRedirect('/attendance', unauthorizedCoAdmin), '/co-admin');
      expect(resolveRouteRedirect('/events/ev1/attendance', unauthorizedCoAdmin), '/co-admin');
      expect(resolveRouteRedirect('/reports', unauthorizedCoAdmin), '/co-admin');
      expect(resolveRouteRedirect('/attendance-dashboard', unauthorizedCoAdmin), '/co-admin');
      expect(resolveRouteRedirect('/members/m1/attendance', unauthorizedCoAdmin), '/co-admin');
    });

    test('Member can access /my-attendance but is blocked from admin attendance/reports', () {
      expect(resolveRouteRedirect('/my-attendance', memberUser), isNull);
      expect(resolveRouteRedirect('/attendance', memberUser), '/member');
      expect(resolveRouteRedirect('/events/ev1/attendance', memberUser), '/member');
      expect(resolveRouteRedirect('/reports', memberUser), '/member');
      expect(resolveRouteRedirect('/attendance-dashboard', memberUser), '/member');
      expect(resolveRouteRedirect('/members/m2/attendance', memberUser), '/member');
    });

    test('Unauthenticated user is redirected to /login', () {
      expect(resolveRouteRedirect('/attendance', null), '/login');
      expect(resolveRouteRedirect('/reports', null), '/login');
      expect(resolveRouteRedirect('/login', null), isNull);
    });
  });

  group('ReportService Combined Filters', () {
    const evJan = MandalEvent(
      id: 'ev-jan',
      name: 'Jan Sabha',
      date: '2026-01-15',
      time: '07:00 PM',
      venue: 'Mandir',
      description: '',
      status: EventStatus.completed,
      attendanceStatus: EventAttendanceStatus.completed,
      createdBy: 'ma1',
    );
    const evFeb = MandalEvent(
      id: 'ev-feb',
      name: 'Feb Utsav',
      date: '2026-02-20',
      time: '07:00 PM',
      venue: 'Mandir',
      description: '',
      status: EventStatus.completed,
      attendanceStatus: EventAttendanceStatus.completed,
      createdBy: 'ma1',
    );

    const m1 = Member(
      id: 'm1',
      memberNumber: 1,
      fullName: 'Ramesh',
      mobileNumber: '9876543210',
      email: 'r@example.com',
      status: 'active',
    );
    const m2 = Member(
      id: 'm2',
      memberNumber: 2,
      fullName: 'Suresh',
      mobileNumber: '9876543211',
      email: 's@example.com',
      status: 'active',
    );

    final records = [
      const AttendanceRecord(
        id: 'r1',
        eventId: 'ev-jan',
        eventName: 'Jan Sabha',
        eventDate: '2026-01-15',
        memberId: 'm1',
        memberNumber: 1,
        memberName: 'Ramesh',
        status: AttendanceStatus.present,
        attendanceType: AttendanceType.online,
        markedBy: 'ma1',
      ),
      const AttendanceRecord(
        id: 'r2',
        eventId: 'ev-jan',
        eventName: 'Jan Sabha',
        eventDate: '2026-01-15',
        memberId: 'm2',
        memberNumber: 2,
        memberName: 'Suresh',
        status: AttendanceStatus.present,
        attendanceType: AttendanceType.offline,
        markedBy: 'ma1',
      ),
      const AttendanceRecord(
        id: 'r3',
        eventId: 'ev-feb',
        eventName: 'Feb Utsav',
        eventDate: '2026-02-20',
        memberId: 'm1',
        memberNumber: 1,
        memberName: 'Ramesh',
        status: AttendanceStatus.absent,
        markedBy: 'ma1',
      ),
      const AttendanceRecord(
        id: 'r4',
        eventId: 'ev-feb',
        eventName: 'Feb Utsav',
        eventDate: '2026-02-20',
        memberId: 'm2',
        memberNumber: 2,
        memberName: 'Suresh',
        status: AttendanceStatus.present,
        attendanceType: AttendanceType.offline,
        markedBy: 'ma1',
      ),
    ];

    test('onlineOnly & offlineOnly mode filters work on Event and Member reports', () {
      final onlineEvents = ReportService.buildEventReport(
        events: [evJan, evFeb],
        records: records,
        modeFilter: ReportModeFilter.onlineOnly,
      );
      expect(onlineEvents.map((r) => r.event.id).toList(), ['ev-jan']);
      expect(onlineEvents.first.online, 1);

      final offlineMembers = ReportService.buildMemberReport(
        members: [m1, m2],
        records: records,
        modeFilter: ReportModeFilter.offlineOnly,
      );
      expect(offlineMembers.map((r) => r.member.id).toList(), ['m2']);
      expect(offlineMembers.first.offline, 2);
    });

    test('single-event, single-member, and date range combine accurately', () {
      final combinedEventRows = ReportService.buildEventReport(
        events: [evJan, evFeb],
        records: records,
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 1, 31),
        eventId: 'ev-jan',
        memberId: 'm1',
        modeFilter: ReportModeFilter.onlineOnly,
      );
      expect(combinedEventRows.length, 1);
      expect(combinedEventRows.first.total, 1);
      expect(combinedEventRows.first.online, 1);
      expect(combinedEventRows.first.offline, 0);

      final combinedMemberRows = ReportService.buildMemberReport(
        members: [m1, m2],
        records: records,
        startDate: DateTime(2026, 2, 1),
        endDate: DateTime(2026, 2, 28),
        eventId: 'ev-feb',
        memberId: 'm2',
        modeFilter: ReportModeFilter.offlineOnly,
      );
      expect(combinedMemberRows.length, 1);
      expect(combinedMemberRows.first.member.id, 'm2');
      expect(combinedMemberRows.first.offline, 1);
      expect(combinedMemberRows.first.totalEvents, 1);
    });
  });

  group('AttendanceDashboardScreen Scoped Attendance', () {
    testWidgets(
      'queries scopedAttendanceProvider by period and preserves dashboard counts',
      (tester) async {
        final now = DateTime.now();
        final currentYear = now.year;
        final currentDateStr =
            '${currentYear.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-01';
        final oldYearDateStr = '${(currentYear - 1).toString().padLeft(4, '0')}-05-10';

        final evCurrent = MandalEvent(
          id: 'ev-cur',
          name: 'Current Year Sabha',
          date: currentDateStr,
          time: '07:00 PM',
          venue: 'Loyadham',
          description: '',
          status: EventStatus.planned,
          attendanceStatus: EventAttendanceStatus.completed,
          createdBy: 'ma1',
        );
        final evHistorical = MandalEvent(
          id: 'ev-old',
          name: 'Historical Sabha',
          date: oldYearDateStr,
          time: '07:00 PM',
          venue: 'Loyadham',
          description: '',
          status: EventStatus.planned,
          attendanceStatus: EventAttendanceStatus.completed,
          createdBy: 'ma1',
        );

        const m1 = Member(
          id: 'm1',
          memberNumber: 1,
          fullName: 'Ramesh',
          mobileNumber: '9000000001',
          email: 'r@example.com',
          status: 'active',
        );
        const m2 = Member(
          id: 'm2',
          memberNumber: 2,
          fullName: 'Suresh',
          mobileNumber: '9000000002',
          email: 's@example.com',
          status: 'active',
        );

        final currentRecords = [
          AttendanceRecord(
            id: 'r1',
            eventId: 'ev-cur',
            eventName: evCurrent.name,
            eventDate: evCurrent.date,
            memberId: 'm1',
            memberNumber: 1,
            memberName: 'Ramesh',
            status: AttendanceStatus.present,
            attendanceType: AttendanceType.online,
            markedBy: 'ma1',
          ),
          AttendanceRecord(
            id: 'r2',
            eventId: 'ev-cur',
            eventName: evCurrent.name,
            eventDate: evCurrent.date,
            memberId: 'm2',
            memberNumber: 2,
            memberName: 'Suresh',
            status: AttendanceStatus.absent,
            markedBy: 'ma1',
          ),
        ];

        final allRecords = [
          ...currentRecords,
          AttendanceRecord(
            id: 'r3',
            eventId: 'ev-old',
            eventName: evHistorical.name,
            eventDate: evHistorical.date,
            memberId: 'm1',
            memberNumber: 1,
            memberName: 'Ramesh',
            status: AttendanceStatus.present,
            attendanceType: AttendanceType.offline,
            markedBy: 'ma1',
          ),
          AttendanceRecord(
            id: 'r4',
            eventId: 'ev-old',
            eventName: evHistorical.name,
            eventDate: evHistorical.date,
            memberId: 'm2',
            memberNumber: 2,
            memberName: 'Suresh',
            status: AttendanceStatus.present,
            attendanceType: AttendanceType.offline,
            markedBy: 'ma1',
          ),
        ];

        final requestedScopes = <AttendanceQueryScope>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              eventsStreamProvider
                  .overrideWith((ref) => Stream.value([evCurrent, evHistorical])),
              membersStreamProvider.overrideWith((ref) => Stream.value([m1, m2])),
              scopedAttendanceProvider.overrideWith((ref, scope) async {
                requestedScopes.add(scope);
                if (scope.startDate == null && scope.endDate == null) {
                  return allRecords;
                }
                return currentRecords;
              }),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: AttendanceDashboardScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Default period: This Year (bounded startDate/endDate)
        expect(requestedScopes.length, 1);
        expect(requestedScopes.first.startDate, DateTime(currentYear, 1, 1));
        expect(requestedScopes.first.endDate, DateTime(currentYear, 12, 31));
        expect(find.text('Current Year Sabha'), findsOneWidget);
        expect(find.text('Historical Sabha'), findsNothing);
        expect(find.textContaining('Online: 1  •  Offline: 0'), findsOneWidget);

        // Switch to All period: loads historical attendance too
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();

        expect(requestedScopes.length, 2);
        expect(requestedScopes.last.startDate, isNull);
        expect(requestedScopes.last.endDate, isNull);
        expect(find.text('Current Year Sabha'), findsOneWidget);
        expect(find.text('Historical Sabha'), findsOneWidget);
        expect(find.textContaining('Online: 1  •  Offline: 2'), findsOneWidget);
      },
    );
  });
}

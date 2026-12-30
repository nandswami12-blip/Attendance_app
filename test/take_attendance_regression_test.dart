import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:nand_kishor_mandal_loyadham/core/models/app_user.dart';
import 'package:nand_kishor_mandal_loyadham/features/attendance/data/attendance_repository.dart';
import 'package:nand_kishor_mandal_loyadham/features/attendance/domain/attendance_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/attendance/presentation/take_attendance_screen.dart';
import 'package:nand_kishor_mandal_loyadham/features/auth/presentation/auth_controller.dart';
import 'package:nand_kishor_mandal_loyadham/features/events/domain/event_model.dart';
import 'package:nand_kishor_mandal_loyadham/features/members/data/member_repository.dart';
import 'package:nand_kishor_mandal_loyadham/features/members/domain/member_model.dart';

void main() {
  testWidgets(
    'TakeAttendanceScreen waits for attendance stream and preserves saved Present Online and Leave marks',
    (tester) async {
      final membersController = StreamController<List<Member>>();
      final attendanceController = StreamController<List<AttendanceRecord>>();
      addTearDown(() async {
        await membersController.close();
        await attendanceController.close();
      });

      const testEvent = MandalEvent(
        id: 'ev-race-1',
        name: 'Sabha Race Test',
        date: '2026-12-13',
        time: '07:00 PM',
        venue: 'Loyadham',
        description: '',
        status: EventStatus.planned,
        attendanceStatus: EventAttendanceStatus.inProgress,
        createdBy: 'admin-1',
      );

      final testMembers = [
        const Member(
          id: 'm-1',
          memberNumber: 1,
          fullName: 'Ramesh Patel',
          mobileNumber: '9876543210',
          email: 'ramesh@example.com',
          status: 'active',
        ),
        const Member(
          id: 'm-2',
          memberNumber: 2,
          fullName: 'Suresh Shah',
          mobileNumber: '9876543211',
          email: 'suresh@example.com',
          status: 'active',
        ),
      ];

      final savedAttendance = [
        const AttendanceRecord(
          id: 'att-1',
          eventId: 'ev-race-1',
          eventName: 'Sabha Race Test',
          eventDate: '2026-12-13',
          memberId: 'm-1',
          memberNumber: 1,
          memberName: 'Ramesh Patel',
          status: AttendanceStatus.present,
          attendanceType: AttendanceType.online,
          markedBy: 'admin-1',
        ),
        const AttendanceRecord(
          id: 'att-2',
          eventId: 'ev-race-1',
          eventName: 'Sabha Race Test',
          eventDate: '2026-12-13',
          memberId: 'm-2',
          memberNumber: 2,
          memberName: 'Suresh Shah',
          status: AttendanceStatus.leave,
          attendanceType: null,
          markedBy: 'admin-1',
        ),
      ];

      const adminUser = AppUser(
        uid: 'admin-1',
        name: 'Main Admin',
        mobileNumber: '9999999999',
        email: 'admin@example.com',
        role: UserRole.mainAdmin,
        status: 'active',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppUserProvider.overrideWith(() => _TestUserNotifier(adminUser)),
            membersStreamProvider.overrideWith((ref) => membersController.stream),
            eventAttendanceStreamProvider('ev-race-1')
                .overrideWith((ref) => attendanceController.stream),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TakeAttendanceScreen(event: testEvent),
          ),
        ),
      );

      // 1. Members stream emits FIRST while attendance stream is still loading
      membersController.add(testMembers);
      await tester.pump();

      // Must still show loading spinner and NOT render default Absent marks or Save buttons
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Ramesh Patel'), findsNothing);
      expect(find.text('Save Progress'), findsNothing);

      // 2. Attendance stream emits AFTER members stream
      attendanceController.add(savedAttendance);
      await tester.pumpAndSettle();

      // Saved Present (Online) and Leave must be preserved (Online = 1, Leave = 1, Offline = 0, Absent = 0)
      expect(find.text('1. Ramesh Patel'), findsOneWidget);
      expect(find.text('2. Suresh Shah'), findsOneWidget);

      final rameshCard = find.ancestor(
        of: find.text('1. Ramesh Patel'),
        matching: find.byType(Card),
      );
      final rameshOnlineChip = tester.widget<ChoiceChip>(
        find.descendant(
          of: rameshCard,
          matching: find.ancestor(
            of: find.textContaining('Online'),
            matching: find.byType(ChoiceChip),
          ),
        ),
      );
      expect(rameshOnlineChip.selected, isTrue);

      final sureshCard = find.ancestor(
        of: find.text('2. Suresh Shah'),
        matching: find.byType(Card),
      );
      final sureshLeaveChip = tester.widget<ChoiceChip>(
        find.descendant(
          of: sureshCard,
          matching: find.ancestor(
            of: find.text('Leave'),
            matching: find.byType(ChoiceChip),
          ),
        ),
      );
      expect(sureshLeaveChip.selected, isTrue);
    },
  );

  testWidgets(
    'TakeAttendanceScreen shows error feedback and preserves entered marks when save fails',
    (tester) async {
      const testEvent = MandalEvent(
        id: 'ev-save-err',
        name: 'Save Error Event',
        date: '2026-12-13',
        time: '07:00 PM',
        venue: 'Loyadham',
        description: '',
        status: EventStatus.planned,
        attendanceStatus: EventAttendanceStatus.inProgress,
        createdBy: 'admin-1',
      );
      final testMembers = [
        const Member(
          id: 'm-1',
          memberNumber: 1,
          fullName: 'Ramesh Patel',
          mobileNumber: '9876543210',
          email: 'ramesh@example.com',
          status: 'active',
        ),
      ];
      const adminUser = AppUser(
        uid: 'admin-1',
        name: 'Main Admin',
        mobileNumber: '9999999999',
        email: 'admin@example.com',
        role: UserRole.mainAdmin,
        status: 'active',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppUserProvider.overrideWith(() => _TestUserNotifier(adminUser)),
            attendanceRepositoryProvider.overrideWithValue(_FailingAttendanceRepository()),
            membersStreamProvider.overrideWith((ref) => Stream.value(testMembers)),
            eventAttendanceStreamProvider('ev-save-err')
                .overrideWith((ref) => Stream.value(const <AttendanceRecord>[])),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TakeAttendanceScreen(event: testEvent),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mark Ramesh Patel as Present (Online)
      final rameshCard = find.ancestor(
        of: find.text('1. Ramesh Patel'),
        matching: find.byType(Card),
      );
      await tester.tap(
        find.descendant(of: rameshCard, matching: find.textContaining('Online')),
      );
      await tester.pumpAndSettle();

      // Tap Save Progress -> Confirm
      await tester.tap(find.text('Save Progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      // Error feedback shown, success message NOT shown, and Online mark preserved
      expect(find.textContaining('Permission denied'), findsOneWidget);
      expect(find.text('Attendance saved successfully'), findsNothing);
      final onlineChip = tester.widget<ChoiceChip>(
        find.descendant(
          of: rameshCard,
          matching: find.ancestor(
            of: find.textContaining('Online'),
            matching: find.byType(ChoiceChip),
          ),
        ),
      );
      expect(onlineChip.selected, isTrue);
    },
  );

  testWidgets(
    'TakeAttendanceScreen shows error feedback and preserves record when historical edit fails',
    (tester) async {
      const completedEvent = MandalEvent(
        id: 'ev-edit-err',
        name: 'Completed Event',
        date: '2026-12-10',
        time: '07:00 PM',
        venue: 'Loyadham',
        description: '',
        status: EventStatus.completed,
        attendanceStatus: EventAttendanceStatus.completed,
        createdBy: 'admin-1',
      );
      final testMembers = [
        const Member(
          id: 'm-1',
          memberNumber: 1,
          fullName: 'Ramesh Patel',
          mobileNumber: '9876543210',
          email: 'ramesh@example.com',
          status: 'active',
        ),
      ];
      final existing = [
        const AttendanceRecord(
          id: 'att-1',
          eventId: 'ev-edit-err',
          eventName: 'Completed Event',
          eventDate: '2026-12-10',
          memberId: 'm-1',
          memberNumber: 1,
          memberName: 'Ramesh Patel',
          status: AttendanceStatus.absent,
          markedBy: 'admin-1',
        ),
      ];
      const adminUser = AppUser(
        uid: 'admin-1',
        name: 'Main Admin',
        mobileNumber: '9999999999',
        email: 'admin@example.com',
        role: UserRole.mainAdmin,
        status: 'active',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppUserProvider.overrideWith(() => _TestUserNotifier(adminUser)),
            attendanceRepositoryProvider.overrideWithValue(_FailingAttendanceRepository()),
            membersStreamProvider.overrideWith((ref) => Stream.value(testMembers)),
            eventAttendanceStreamProvider('ev-edit-err')
                .overrideWith((ref) => Stream.value(existing)),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TakeAttendanceScreen(event: completedEvent),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.edit_note));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Online').last);
      await tester.enterText(find.byType(TextFormField).last, 'Joined late');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Permission denied'), findsOneWidget);
      // Original Absent selection remains preserved
      final rameshCard = find.ancestor(
        of: find.text('1. Ramesh Patel'),
        matching: find.byType(Card),
      );
      final absentChip = tester.widget<ChoiceChip>(
        find.descendant(
          of: rameshCard,
          matching: find.ancestor(
            of: find.text('Absent'),
            matching: find.byType(ChoiceChip),
          ),
        ),
      );
      expect(absentChip.selected, isTrue);
    },
  );

  testWidgets(
    'TakeAttendanceScreen retries membersStreamProvider on error and preserves saved attendance',
    (tester) async {
      var membersAttempts = 0;

      const retryEvent = MandalEvent(
        id: 'ev-retry-1',
        name: 'Sabha Retry Test',
        date: '2026-12-13',
        time: '07:00 PM',
        venue: 'Loyadham',
        description: '',
        status: EventStatus.planned,
        attendanceStatus: EventAttendanceStatus.inProgress,
        createdBy: 'admin-1',
      );

      final testMembers = [
        const Member(
          id: 'm-1',
          memberNumber: 1,
          fullName: 'Ramesh Patel',
          mobileNumber: '9876543210',
          email: 'ramesh@example.com',
          status: 'active',
        ),
        const Member(
          id: 'm-2',
          memberNumber: 2,
          fullName: 'Suresh Shah',
          mobileNumber: '9876543211',
          email: 'suresh@example.com',
          status: 'active',
        ),
      ];

      final savedAttendance = [
        const AttendanceRecord(
          id: 'att-r1',
          eventId: 'ev-retry-1',
          eventName: 'Sabha Retry Test',
          eventDate: '2026-12-13',
          memberId: 'm-1',
          memberNumber: 1,
          memberName: 'Ramesh Patel',
          status: AttendanceStatus.present,
          attendanceType: AttendanceType.online,
          markedBy: 'admin-1',
        ),
        const AttendanceRecord(
          id: 'att-r2',
          eventId: 'ev-retry-1',
          eventName: 'Sabha Retry Test',
          eventDate: '2026-12-13',
          memberId: 'm-2',
          memberNumber: 2,
          memberName: 'Suresh Shah',
          status: AttendanceStatus.leave,
          attendanceType: null,
          markedBy: 'admin-1',
        ),
      ];

      const adminUser = AppUser(
        uid: 'admin-1',
        name: 'Main Admin',
        mobileNumber: '9999999999',
        email: 'admin@example.com',
        role: UserRole.mainAdmin,
        status: 'active',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppUserProvider.overrideWith(() => _TestUserNotifier(adminUser)),
            membersStreamProvider.overrideWith((ref) {
              membersAttempts++;
              if (membersAttempts == 1) {
                return Stream<List<Member>>.error(
                  Exception('Members load failed'),
                );
              }
              return Stream.value(testMembers);
            }),
            eventAttendanceStreamProvider('ev-retry-1')
                .overrideWith((ref) => Stream.value(savedAttendance)),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TakeAttendanceScreen(event: retryEvent),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Error state is shown with Retry button, and Save buttons are not shown.
      expect(membersAttempts, 1);
      expect(find.textContaining('Members load failed'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Save Progress'), findsNothing);

      // Tap Retry to trigger a fresh membersStreamProvider subscription.
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(membersAttempts, 2);
      expect(find.text('1. Ramesh Patel'), findsOneWidget);
      expect(find.text('2. Suresh Shah'), findsOneWidget);

      final rameshCard = find.ancestor(
        of: find.text('1. Ramesh Patel'),
        matching: find.byType(Card),
      );
      final onlineChip = tester.widget<ChoiceChip>(
        find.descendant(
          of: rameshCard,
          matching: find.ancestor(
            of: find.textContaining('Online'),
            matching: find.byType(ChoiceChip),
          ),
        ),
      );
      expect(onlineChip.selected, isTrue);

      final sureshCard = find.ancestor(
        of: find.text('2. Suresh Shah'),
        matching: find.byType(Card),
      );
      final leaveChip = tester.widget<ChoiceChip>(
        find.descendant(
          of: sureshCard,
          matching: find.ancestor(
            of: find.text('Leave'),
            matching: find.byType(ChoiceChip),
          ),
        ),
      );
      expect(leaveChip.selected, isTrue);
    },
  );
}

class _FailingAttendanceRepository extends AttendanceRepository {
  @override
  Future<void> saveAttendanceBatch({
    required MandalEvent event,
    required List<Map<String, dynamic>> entries,
    required bool markCompleted,
  }) async {
    throw Exception('Permission denied');
  }

  @override
  Future<void> editPastAttendance({
    required String eventId,
    required String memberId,
    required AttendanceStatus newStatus,
    required AttendanceType? newType,
    required String reason,
  }) async {
    throw Exception('Only Main Admin can edit past attendance');
  }
}

class _TestUserNotifier extends CurrentAppUserNotifier {
  final AppUser _initial;
  _TestUserNotifier(this._initial);

  @override
  AsyncValue<AppUser?> build() => AsyncData(_initial);
}

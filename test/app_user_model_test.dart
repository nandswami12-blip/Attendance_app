import 'package:flutter_test/flutter_test.dart';
import 'package:nand_kishor_mandal_loyadham/core/models/app_user.dart';

void main() {
  group('CoAdminPermissions', () {
    test('Co-Admin can never edit past attendance', () {
      const perms = CoAdminPermissions(
        canAddMember: true,
        canEditMember: true,
        canTakeAttendance: true,
      );
      expect(perms.canEditPastAttendance, isFalse);
    });

    test('fromMap parses permissions safely', () {
      final perms = CoAdminPermissions.fromMap({
        'canAddMember': true,
        'canCreateEvent': true,
        'canViewReports': true,
      });
      expect(perms.canAddMember, isTrue);
      expect(perms.canCreateEvent, isTrue);
      expect(perms.canViewReports, isTrue);
      expect(perms.canEditMember, isFalse);
      expect(perms.canEditPastAttendance, isFalse);
    });
  });

  group('UserRole', () {
    test('parses roles accurately', () {
      expect(UserRole.fromString('main_admin'), UserRole.mainAdmin);
      expect(UserRole.fromString('co_admin'), UserRole.coAdmin);
      expect(UserRole.fromString('member'), UserRole.member);
      expect(UserRole.fromString(null), UserRole.member);
    });
  });
}

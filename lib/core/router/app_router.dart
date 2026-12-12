import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/admin/presentation/activity_log_screen.dart';
import '../../features/admin/presentation/co_admin_management_screen.dart';
import '../../features/attendance/presentation/attendance_hub_screen.dart';
import '../../features/attendance/presentation/member_attendance_history_screen.dart';
import '../../features/attendance/presentation/take_attendance_screen.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/change_password_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/backup/presentation/backup_restore_screen.dart';
import '../../features/communication/domain/communication_models.dart';
import '../../features/communication/presentation/absent_members_screen.dart';
import '../../features/communication/presentation/reminder_screen.dart';
import '../../features/dashboard/presentation/co_admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/main_admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/member_dashboard_screen.dart';
import '../../features/events/domain/event_model.dart';
import '../../features/events/presentation/event_details_screen.dart';
import '../../features/events/presentation/event_form_screen.dart';
import '../../features/events/presentation/events_list_screen.dart';
import '../../features/gallery/presentation/gallery_screen.dart';
import '../../features/videos/presentation/videos_screen.dart';
import '../../features/members/domain/member_model.dart';
import '../../features/members/presentation/excel_import_screen.dart';
import '../../features/members/presentation/member_details_screen.dart';
import '../../features/members/presentation/member_form_screen.dart';
import '../../features/members/presentation/members_list_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/reports/presentation/attendance_dashboard_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../models/app_user.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == '/' || path == '/login' || path == '/forgot-password') {
        return null;
      }

      final appUser = ref.read(currentAppUserProvider).valueOrNull;
      if (appUser == null) {
        return '/login';
      }

      // Enforce role boundaries on routes
      if (path.startsWith('/admin') && appUser.role != UserRole.mainAdmin) {
        return appUser.role == UserRole.coAdmin ? '/co-admin' : '/member';
      }
      if (path.startsWith('/co-admin') && appUser.role != UserRole.coAdmin) {
        return appUser.role == UserRole.mainAdmin ? '/admin' : '/member';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const MainAdminDashboardScreen(),
      ),
      GoRoute(
        path: '/admin/co-admins',
        builder: (context, state) => const CoAdminManagementScreen(),
      ),
      GoRoute(
        path: '/admin/activity-logs',
        builder: (context, state) => const ActivityLogScreen(),
      ),
      GoRoute(
        path: '/admin/backup',
        builder: (context, state) => const BackupRestoreScreen(),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/attendance-dashboard',
        builder: (context, state) => const AttendanceDashboardScreen(),
      ),
      GoRoute(
        path: '/co-admin',
        builder: (context, state) => const CoAdminDashboardScreen(),
      ),
      GoRoute(
        path: '/member',
        builder: (context, state) => const MemberDashboardScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/gallery',
        builder: (context, state) => const GalleryScreen(),
      ),
      GoRoute(
        path: '/my-attendance',
        builder: (context, state) {
          final user = ref.read(currentAppUserProvider).valueOrNull;
          if (user?.memberId != null && user!.memberId!.isNotEmpty) {
            return MemberAttendanceHistoryScreen(
              memberId: user.memberId!,
              memberName: user.name,
            );
          }
          return const Scaffold(
            body: Center(child: Text('No attendance records yet')),
          );
        },
      ),
      GoRoute(
        path: '/videos',
        builder: (context, state) => const VideosScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/members',
        builder: (context, state) => const MembersListScreen(),
      ),
      GoRoute(
        path: '/members/add',
        builder: (context, state) => const MemberFormScreen(),
      ),
      GoRoute(
        path: '/members/import',
        builder: (context, state) => const ExcelImportScreen(),
      ),
      GoRoute(
        path: '/members/:id',
        builder: (context, state) {
          final member = state.extra as Member;
          return MemberDetailsScreen(member: member);
        },
      ),
      GoRoute(
        path: '/members/:id/edit',
        builder: (context, state) {
          final member = state.extra as Member;
          return MemberFormScreen(existingMember: member);
        },
      ),
      GoRoute(
        path: '/members/:id/attendance',
        builder: (context, state) {
          final member = state.extra as Member;
          return MemberAttendanceHistoryScreen(
            memberId: member.id,
            memberName: member.fullName,
          );
        },
      ),
      GoRoute(
        path: '/events',
        builder: (context, state) => const EventsListScreen(),
      ),
      GoRoute(
        path: '/attendance',
        builder: (context, state) => const AttendanceHubScreen(),
      ),
      GoRoute(
        path: '/events/add',
        builder: (context, state) => const EventFormScreen(),
      ),
      GoRoute(
        path: '/events/:id',
        builder: (context, state) {
          final event = state.extra as MandalEvent;
          return EventDetailsScreen(event: event);
        },
      ),
      GoRoute(
        path: '/events/:id/edit',
        builder: (context, state) {
          final event = state.extra as MandalEvent;
          return EventFormScreen(existingEvent: event);
        },
      ),
      GoRoute(
        path: '/events/:id/attendance',
        builder: (context, state) {
          final event = state.extra as MandalEvent;
          return TakeAttendanceScreen(event: event);
        },
      ),
      GoRoute(
        path: '/events/:id/reminders',
        builder: (context, state) {
          final map = state.extra as Map<String, dynamic>;
          return ReminderScreen(
            event: map['event'] as MandalEvent,
            initialTemplate: map['template'] as ReminderTemplateType? ??
                ReminderTemplateType.reminder,
          );
        },
      ),
      GoRoute(
        path: '/events/:id/absent',
        builder: (context, state) {
          final event = state.extra as MandalEvent;
          return AbsentMembersScreen(event: event);
        },
      ),
    ],
  );
});

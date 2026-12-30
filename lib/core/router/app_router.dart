import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../../features/admin/presentation/activity_log_screen.dart';
import '../../features/admin/presentation/co_admin_management_screen.dart';
import '../../features/attendance/presentation/attendance_hub_screen.dart';
import '../../features/attendance/presentation/member_attendance_history_screen.dart';
import '../../features/attendance/presentation/qr_attendance_scanner_screen.dart';
import '../../features/attendance/presentation/take_attendance_screen.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/change_password_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/backup/presentation/backup_restore_screen.dart';
import '../../features/chat/presentation/chat_broadcast_screen.dart';
import '../../features/chat/presentation/chat_conversation_screen.dart';
import '../../features/chat/presentation/chat_delivery_report_screen.dart';
import '../../features/chat/presentation/chat_inbox_screen.dart';
import '../../features/communication/domain/communication_models.dart';
import '../../features/communication/presentation/absent_members_screen.dart';
import '../../features/communication/presentation/reminder_screen.dart';
import '../../features/dashboard/presentation/co_admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/main_admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/member_dashboard_screen.dart';
import '../../features/events/data/event_repository.dart';
import '../../features/events/domain/event_model.dart';
import '../../features/events/presentation/event_details_screen.dart';
import '../../features/events/presentation/event_form_screen.dart';
import '../../features/events/presentation/events_list_screen.dart';
import '../../features/gallery/presentation/gallery_screen.dart';
import '../../features/hisab/presentation/hisab_diary_screen.dart';
import '../../features/niyam/presentation/niyam_diary_screen.dart';
import '../../features/videos/presentation/videos_screen.dart';
import '../../features/members/domain/member_model.dart';
import '../../features/members/presentation/excel_import_screen.dart';
import '../../features/members/presentation/member_details_screen.dart';
import '../../features/members/presentation/member_form_screen.dart';
import '../../features/members/presentation/members_list_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/reports/presentation/attendance_dashboard_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/seva/presentation/seva_roster_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../models/app_user.dart';

/// Pure route guard helper for role and Co-Admin granular permissions.
String? resolveRouteRedirect(
  String path,
  AppUser? appUser, {
  bool hasRecoverySession = false,
}) {
  if (path == '/' ||
      path == '/login' ||
      path == '/forgot-password' ||
      path == '/login-callback') {
    return null;
  }
  if (path == '/change-password' && hasRecoverySession) {
    return null;
  }
  if (appUser == null) {
    return '/login';
  }

  final fallbackHome = appUser.role == UserRole.mainAdmin
      ? '/admin'
      : (appUser.role == UserRole.coAdmin ? '/co-admin' : '/member');

  // Enforce role boundaries on role-prefixed routes
  if (path.startsWith('/admin') && appUser.role != UserRole.mainAdmin) {
    return fallbackHome;
  }
  if (path.startsWith('/co-admin') && appUser.role != UserRole.coAdmin) {
    return fallbackHome;
  }

  if (appUser.role == UserRole.mainAdmin) {
    return null;
  }

  final perms = appUser.permissions;

  // Attendance taking routes: Main Admin or Co-Admin with canTakeAttendance
  final isAttendanceTakeRoute = path == '/attendance' ||
      (path.startsWith('/events/') && path.endsWith('/attendance'));
  if (isAttendanceTakeRoute) {
    final allowed =
        appUser.role == UserRole.coAdmin && (perms?.canTakeAttendance ?? false);
    return allowed ? null : fallbackHome;
  }

  // Reports & Attendance Dashboard routes: Main Admin or Co-Admin with canViewReports
  if (path == '/reports' || path == '/attendance-dashboard') {
    final allowed =
        appUser.role == UserRole.coAdmin && (perms?.canViewReports ?? false);
    return allowed ? null : fallbackHome;
  }

  // Member attendance history route by memberId: Main Admin or authorized Co-Admin
  if (path.startsWith('/members/') && path.endsWith('/attendance')) {
    final allowed = appUser.role == UserRole.coAdmin &&
        ((perms?.canTakeAttendance ?? false) ||
            (perms?.canViewReports ?? false));
    return allowed ? null : fallbackHome;
  }

  // Private Chat routes:
  // /my-chat is for signed-in Members AND Co-Admins (chatting directly with Main Admin).
  if (path == '/my-chat') {
    return (appUser.role == UserRole.member ||
            appUser.role == UserRole.coAdmin)
        ? null
        : fallbackHome;
  }

  // /chat/broadcast is strictly for Main Admin or Co-Admin with canSendChatBroadcast.
  if (path == '/chat/broadcast') {
    final allowed = appUser.role == UserRole.coAdmin &&
        (perms?.canSendChatBroadcast ?? false);
    return allowed ? null : fallbackHome;
  }

  // /chat, /chat/reports and /chat/conversation/:id are for Main Admin or Co-Admin with chat view/reply permission.
  if (path == '/chat' ||
      path == '/chat/reports' ||
      path.startsWith('/chat/conversation/')) {
    final allowed = appUser.role == UserRole.coAdmin &&
        ((perms?.canViewMemberChats ?? false) ||
            (perms?.canReplyToMemberChats ?? false));
    return allowed ? null : fallbackHome;
  }

  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final appUser = ref.read(currentAppUserProvider).valueOrNull;
      final hasRecoverySession = SupabaseConfig.isConfigured &&
          Supabase.instance.client.auth.currentSession != null;
      return resolveRouteRedirect(
        state.uri.path,
        appUser,
        hasRecoverySession: hasRecoverySession,
      );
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
        path: '/login-callback',
        builder: (context, state) => const _RecoveryCallbackScreen(),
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
        path: '/admin/hisab',
        builder: (context, state) => const HisabDiaryScreen(),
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
        path: '/scan-attendance',
        builder: (context, state) => const QrAttendanceScannerScreen(),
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
          final extraEvent = state.extra;
          if (extraEvent is MandalEvent) {
            return EventDetailsScreen(event: extraEvent);
          }
          final eventId = state.pathParameters['id'] ?? '';
          return _EventDeepLinkScreen(eventId: eventId);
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
      GoRoute(
        path: '/my-chat',
        builder: (context, state) => ChatConversationScreen(
          channel: state.uri.queryParameters['channel'] ?? 'main_admin',
          title: state.uri.queryParameters['title'],
        ),
      ),
      GoRoute(
        path: '/chat',
        builder: (context, state) => ChatInboxScreen(
          initialVibhag: state.uri.queryParameters['vibhag'],
        ),
      ),
      GoRoute(
        path: '/chat/broadcast',
        builder: (context, state) => const ChatBroadcastScreen(),
      ),
      GoRoute(
        path: '/chat/reports',
        builder: (context, state) => const ChatDeliveryReportScreen(),
      ),
      GoRoute(
        path: '/seva',
        builder: (context, state) => const SevaRosterScreen(),
      ),
      GoRoute(
        path: '/niyam-diary',
        builder: (context, state) => const NiyamDiaryScreen(),
      ),
      GoRoute(
        path: '/chat/conversation/:conversationId',
        builder: (context, state) {
          final cid = state.pathParameters['conversationId'] ?? '';
          final extra = state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : const <String, dynamic>{};
          final qp = state.uri.queryParameters;
          return ChatConversationScreen(
            conversationId: cid,
            memberId: (extra['memberId'] as String?) ?? qp['memberId'],
            title: (extra['title'] as String?) ?? qp['title'],
            subtitle: (extra['subtitle'] as String?) ?? qp['subtitle'],
          );
        },
      ),
    ],
  );
});

class _EventDeepLinkScreen extends ConsumerWidget {
  final String eventId;

  const _EventDeepLinkScreen({required this.eventId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventsAsync = ref.watch(eventsStreamProvider);
    return eventsAsync.when(
      data: (events) {
        for (final e in events) {
          if (e.id == eventId) {
            return EventDetailsScreen(event: e);
          }
        }
        return const EventsListScreen();
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const EventsListScreen(),
    );
  }
}

class _RecoveryCallbackScreen extends StatefulWidget {
  const _RecoveryCallbackScreen();

  @override
  State<_RecoveryCallbackScreen> createState() =>
      _RecoveryCallbackScreenState();
}

class _RecoveryCallbackScreenState extends State<_RecoveryCallbackScreen> {
  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    for (var i = 0; i < 12; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      if (SupabaseConfig.isConfigured &&
          Supabase.instance.client.auth.currentSession != null) {
        context.go('/change-password');
        return;
      }
    }
    if (mounted) {
      context.go('/forgot-password');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('પાસવર્ડ રિસેટ લિંક ચકાસાઈ રહી છે...'),
          ],
        ),
      ),
    );
  }
}

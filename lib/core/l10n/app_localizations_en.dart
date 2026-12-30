// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'NAND KISHOR MANDAL LOYADHAM';

  @override
  String get appShortTitle => 'Nand Kishor Mandal';

  @override
  String get loading => 'Loading...';

  @override
  String get welcomeBack => 'Welcome Back';

  @override
  String get loginSubtitle => 'Sign in to continue to Mandal App';

  @override
  String get identifierLabel => 'Mobile Number or Email';

  @override
  String get identifierHint => 'Enter 10-digit mobile or email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordHint => 'Enter your password';

  @override
  String get signIn => 'Sign In';

  @override
  String get forgotPassword => 'Forgot Password?';

  @override
  String get resetPasswordTitle => 'Reset Password';

  @override
  String get resetPasswordSubtitle =>
      'Enter your registered email address to receive a password reset link.';

  @override
  String get emailLabel => 'Email Address';

  @override
  String get sendResetLink => 'Send Reset Link';

  @override
  String get resetEmailSent =>
      'Password reset email sent. Please check your inbox.';

  @override
  String get backToLogin => 'Back to Login';

  @override
  String get fieldRequired => 'This field is required';

  @override
  String get invalidEmail => 'Please enter a valid email address';

  @override
  String get invalidIdentifier => 'Enter a valid mobile number or email';

  @override
  String get accountInactive =>
      'Your account is inactive. Please contact Main Admin.';

  @override
  String get loginFailed => 'Login failed. Please check your credentials.';

  @override
  String get roleMainAdmin => 'Main Admin';

  @override
  String get roleCoAdmin => 'Co-Admin';

  @override
  String get roleMember => 'Member';

  @override
  String get dashboard => 'Dashboard';

  @override
  String get members => 'Members';

  @override
  String get events => 'Events';

  @override
  String get attendance => 'Attendance';

  @override
  String get reports => 'Reports';

  @override
  String get settings => 'Settings';

  @override
  String get coAdminManagement => 'Co-Admin Management';

  @override
  String get language => 'Language';

  @override
  String get english => 'English';

  @override
  String get gujarati => 'Gujarati';

  @override
  String get selectLanguage => 'Select Language';

  @override
  String get logout => 'Logout';

  @override
  String get logoutConfirmTitle => 'Confirm Logout';

  @override
  String get logoutConfirmMessage => 'Are you sure you want to log out?';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get save => 'Save';

  @override
  String get totalMembers => 'Total Members';

  @override
  String get activeMembers => 'Active Members';

  @override
  String get inactiveMembers => 'Inactive Members';

  @override
  String get upcomingEvent => 'Upcoming Event';

  @override
  String get noUpcomingEvents => 'No upcoming events yet';

  @override
  String get quickActions => 'Quick Actions';

  @override
  String get addMember => 'Add Member';

  @override
  String get createEvent => 'Create Event';

  @override
  String get takeAttendance => 'Take Attendance';

  @override
  String get viewReports => 'View Reports';

  @override
  String get backupRestore => 'Backup & Restore';

  @override
  String get activityLog => 'Activity Log';

  @override
  String get comingInNextPhase => 'Available in upcoming phase';

  @override
  String get myProfile => 'My Profile';

  @override
  String get myAttendance => 'My Attendance';

  @override
  String get upcomingEvents => 'Upcoming Events';

  @override
  String get mobileNumber => 'Mobile Number';

  @override
  String get fullName => 'Full Name';

  @override
  String get statusActive => 'Active';

  @override
  String get statusInactive => 'Inactive';

  @override
  String get addCoAdmin => 'Add Co-Admin';

  @override
  String get createCoAdmin => 'Create Co-Admin';

  @override
  String get permissions => 'Permissions';

  @override
  String get noCoAdminsFound => 'No Co-Admins added yet';

  @override
  String get coAdminCreated => 'Co-Admin account created successfully';

  @override
  String get permissionsUpdated => 'Permissions updated successfully';

  @override
  String get permAddMember => 'Add Member';

  @override
  String get permEditMember => 'Edit Member';

  @override
  String get permToggleMemberStatus => 'Activate / Deactivate Member';

  @override
  String get permCreateEvent => 'Create Event';

  @override
  String get permEditEvent => 'Edit Event';

  @override
  String get permCancelEvent => 'Cancel Event';

  @override
  String get permTakeAttendance => 'Take Attendance';

  @override
  String get permViewReports => 'View Reports';

  @override
  String get permPrepareReminders => 'Prepare WhatsApp Reminders';

  @override
  String get pastAttendanceAdminOnly =>
      'Note: Editing past attendance is restricted to Main Admin only.';

  @override
  String get sendPasswordReset => 'Send Password Reset Email';

  @override
  String get firebaseNotConfigured =>
      'Backend is not configured yet. Follow SETUP.md to connect your free Supabase project.';

  @override
  String get searchMembersHint => 'Search by name, #number, or mobile';

  @override
  String get filterAll => 'All';

  @override
  String get sortNumberAsc => 'Number (1-9)';

  @override
  String get sortNumberDesc => 'Number (9-1)';

  @override
  String get sortNameAsc => 'Name (A-Z)';

  @override
  String get noMembersFound => 'No members found';

  @override
  String get memberNumberLabel => 'Member #';

  @override
  String get notesLabel => 'Notes (Optional)';

  @override
  String get initialPasswordLabel => 'Initial Temporary Password';

  @override
  String get editMember => 'Edit Member';

  @override
  String get memberDetails => 'Member Details';

  @override
  String get pickPhoto => 'Select Profile Photo';

  @override
  String get camera => 'Camera';

  @override
  String get gallery => 'Gallery';

  @override
  String get activateMember => 'Activate Member';

  @override
  String get deactivateMember => 'Deactivate Member';

  @override
  String get confirmStatusChange => 'Confirm Status Change';

  @override
  String get deactivateWarning =>
      'Deactivating keeps all past attendance and reports intact, but disables login.';

  @override
  String get memberSaved => 'Member saved successfully';

  @override
  String get duplicateMobileError =>
      'A member with this mobile number already exists.';

  @override
  String get duplicateEmailError => 'A member with this email already exists.';

  @override
  String get callMember => 'Call';

  @override
  String get confirmCallTitle => 'Confirm Call';

  @override
  String get confirmCallMessage => 'Open dialer to call';

  @override
  String get viewAttendanceHistory => 'View Attendance History';

  @override
  String get excelImport => 'Excel Import';

  @override
  String get pickExcelFile => 'Select Excel File (.xlsx)';

  @override
  String get columnMapping => 'Column Mapping';

  @override
  String get previewImport => 'Preview Import';

  @override
  String get confirmImport => 'Confirm Import';

  @override
  String get rowStatusValid => 'Valid';

  @override
  String get rowStatusDuplicate => 'Duplicate';

  @override
  String get rowStatusInvalid => 'Invalid';

  @override
  String get rowStatusSkipped => 'Skipped';

  @override
  String get importSummaryTitle => 'Import Summary';

  @override
  String get importedCount => 'Imported';

  @override
  String get skippedCount => 'Skipped';

  @override
  String get duplicateCount => 'Duplicate';

  @override
  String get invalidCount => 'Invalid';

  @override
  String get skipRow => 'Skip';

  @override
  String get includeRow => 'Include';

  @override
  String get editRow => 'Edit Row';

  @override
  String get defaultImportPasswordLabel =>
      'Default Temporary Password for Imported Members';

  @override
  String get eventNameLabel => 'Event Name';

  @override
  String get eventDateLabel => 'Event Date';

  @override
  String get eventTimeLabel => 'Event Time';

  @override
  String get eventVenueLabel => 'Location / Venue';

  @override
  String get eventDescriptionLabel => 'Description';

  @override
  String get editEvent => 'Edit Event';

  @override
  String get cancelEvent => 'Cancel Event';

  @override
  String get confirmCancelEvent =>
      'Are you sure you want to cancel this event?';

  @override
  String get eventSaved => 'Event saved successfully';

  @override
  String get noEventsFound => 'No events found';

  @override
  String get statusPlanned => 'Planned';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get attendanceNotStarted => 'Not Started';

  @override
  String get attendanceInProgress => 'In Progress';

  @override
  String get attendanceCompleted => 'Completed';

  @override
  String get presentOnline => 'Online';

  @override
  String get presentOffline => 'Offline';

  @override
  String get statusPresent => 'Present';

  @override
  String get statusAbsent => 'Absent';

  @override
  String get statusLeave => 'Leave';

  @override
  String get saveProgress => 'Save Progress';

  @override
  String get completeAttendance => 'Complete Attendance';

  @override
  String get attendanceSummaryTitle => 'Attendance Summary';

  @override
  String get attendanceSaved => 'Attendance saved successfully';

  @override
  String get editAttendanceReasonLabel =>
      'Reason for Editing Past Attendance (Required)';

  @override
  String get editPastAttendanceTitle => 'Edit Past Attendance';

  @override
  String get noAttendanceHistory => 'No attendance records yet';

  @override
  String get sendReminder => 'Send Reminder';

  @override
  String get whatsappConsent => 'WhatsApp Opt-in Consent';

  @override
  String get consentGranted => 'Consented';

  @override
  String get consentNotGranted => 'Not Consented';

  @override
  String get consentMethodLabel => 'Consent Method';

  @override
  String get consentInPerson => 'In-Person';

  @override
  String get consentWritten => 'Written Form';

  @override
  String get consentApp => 'Member App';

  @override
  String get consentWithdrawn => 'Withdrawn';

  @override
  String get updateConsent => 'Update WhatsApp Consent';

  @override
  String get consentNotice =>
      'WhatsApp reminders are only prepared for members who have opted in.';

  @override
  String get reminderAudience => 'Reminder Audience';

  @override
  String get selectTemplate => 'Select Message Template';

  @override
  String get templateNewEvent => 'New Event Announcement';

  @override
  String get templateReminder => 'Event Reminder';

  @override
  String get templateAbsent => 'Absent Member Message';

  @override
  String get templateChanged => 'Event Schedule/Venue Changed';

  @override
  String get templateCancelled => 'Event Cancelled';

  @override
  String get messagePreview => 'Message Preview';

  @override
  String get openWhatsapp => 'Open WhatsApp';

  @override
  String get statusWhatsappOpened => 'WhatsApp Opened (Pending to Send)';

  @override
  String get whatsappManualNote =>
      'Final Send action must be completed inside WhatsApp.';

  @override
  String get absentMembers => 'Absent Members';

  @override
  String get noAbsentMembers => 'No absent members for this event';

  @override
  String get callNext => 'Call Next';

  @override
  String get attendanceDashboard => 'Attendance Dashboard';

  @override
  String get attendancePercentage => 'Attendance %';

  @override
  String get eventWiseReport => 'Event-wise Report';

  @override
  String get memberWiseReport => 'Member-wise Report';

  @override
  String get dateRange => 'Date Range';

  @override
  String get thisMonth => 'This Month';

  @override
  String get thisYear => 'This Year';

  @override
  String get customRange => 'Custom Range';

  @override
  String get exportPdf => 'Export PDF';

  @override
  String get exportExcel => 'Export Excel';

  @override
  String get exportCsv => 'Export CSV';

  @override
  String get noActivityLogs => 'No activity logs yet';

  @override
  String get recentEvents => 'Recent Events';

  @override
  String get lastAttendance => 'Last Attendance';

  @override
  String get googleDriveAccount => 'Mandal Google Drive Account';

  @override
  String get connectGoogleDrive => 'Sign in to Mandal Google Drive';

  @override
  String get disconnectGoogleDrive => 'Sign out of Google Drive';

  @override
  String get createBackupNow => 'Create Manual Backup Now';

  @override
  String get backupSuccess => 'Backup uploaded to Google Drive successfully';

  @override
  String get backupFailed =>
      'Backup failed. Please check connection and permissions.';

  @override
  String get availableBackups => 'Available Drive Backups';

  @override
  String get noBackupsFound => 'No backups found in Google Drive';

  @override
  String get restoreBackup => 'Restore';

  @override
  String get restoreWarningTitle => 'Confirm Data Restore';

  @override
  String get restoreWarningMessage =>
      'Restoring will overwrite current Firestore data with this backup. A safety backup of current data will be created first. Continue?';

  @override
  String get restoreSuccess => 'Backup restored and verified successfully';

  @override
  String get backupScopeNote =>
      'Includes Firestore collections & photo URLs. Firebase Auth passwords are managed securely by Firebase Authentication.';

  @override
  String get jaySwaminarayan => '|| Jay Swaminarayan ||';

  @override
  String get changePassword => 'Change Password';

  @override
  String get newPasswordLabel => 'New Password';

  @override
  String get confirmPasswordLabel => 'Confirm New Password';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match';

  @override
  String get passwordChangedSuccess => 'Password updated successfully';

  @override
  String get totalCoAdmins => 'Co-Admins';

  @override
  String get latestActivity => 'Latest Activity';

  @override
  String get addressLabel => 'Address (Optional)';

  @override
  String get dobLabel => 'Date of Birth (Optional)';

  @override
  String get genderLabel => 'Gender (Optional)';

  @override
  String get joinDateLabel => 'Join Date';

  @override
  String get attendedCount => 'Attended';

  @override
  String get missedCount => 'Missed';

  @override
  String get yourAttendance => 'Your Attendance';

  @override
  String get aboutMandal => 'About Mandal';

  @override
  String get consentPending => 'Pending';

  @override
  String get chatTitle => 'Private Chat';

  @override
  String get chatInboxTitle => 'Member Chats';

  @override
  String get chatWithMandal => 'Chat with Mandal';

  @override
  String get chatEmptyInbox => 'No conversations yet';

  @override
  String get chatEmptyMessages => 'No messages yet. Say Jay Swaminarayan!';

  @override
  String get chatSearchHint => 'Search by member name or number...';

  @override
  String get chatTypeMessage => 'Type a message...';

  @override
  String get chatSend => 'Send';

  @override
  String get chatSendFailed => 'Failed to send message';

  @override
  String get chatReadOnlyNotice =>
      'View-only access. You do not have permission to reply.';

  @override
  String get chatBroadcastTitle => 'Broadcast Message';

  @override
  String get chatBroadcastSubtitle =>
      'Sent privately to each member\'s 1-to-1 chat';

  @override
  String get chatBroadcastTitleOptional => 'Title (Optional)';

  @override
  String get chatBroadcastMessageLabel => 'Message';

  @override
  String get chatBroadcastAllActive => 'All Active Members';

  @override
  String get chatBroadcastSelected => 'Selected Members';

  @override
  String get chatBroadcastConfirmTitle => 'Confirm Broadcast';

  @override
  String chatBroadcastConfirmBody(int count) {
    return 'Send this private message to $count active member(s)?';
  }

  @override
  String chatBroadcastSent(int count) {
    return 'Broadcast sent to $count member(s)';
  }

  @override
  String get chatNewConversation => 'Start Chat';

  @override
  String get chatSelectMember => 'Select Member';

  @override
  String get chatBroadcastBadge => 'Broadcast';

  @override
  String get chatEventBadge => 'Event';

  @override
  String get chatReminderBadge => 'Reminder';

  @override
  String get permViewMemberChats => 'View Member Chats';

  @override
  String get permReplyToMemberChats => 'Reply to Member Chats';

  @override
  String get permSendChatBroadcast => 'Send Chat Broadcast';

  @override
  String get pushNotificationsTitle => 'Push Notifications';

  @override
  String get pushStatusGranted =>
      'Enabled — you will receive event and chat alerts';

  @override
  String get pushStatusDenied =>
      'Permission denied — enable notifications in device settings';

  @override
  String get pushStatusDisabled => 'Notifications not enabled yet';

  @override
  String get pushStatusUnconfigured =>
      'Push service not configured on this build';

  @override
  String get enableNotifications => 'Enable Notifications';
}

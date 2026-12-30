import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_gu.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('gu')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'NAND KISHOR MANDAL LOYADHAM'**
  String get appTitle;

  /// No description provided for @appShortTitle.
  ///
  /// In en, this message translates to:
  /// **'Nand Kishor Mandal'**
  String get appShortTitle;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get welcomeBack;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue to Mandal App'**
  String get loginSubtitle;

  /// No description provided for @identifierLabel.
  ///
  /// In en, this message translates to:
  /// **'Mobile Number or Email'**
  String get identifierLabel;

  /// No description provided for @identifierHint.
  ///
  /// In en, this message translates to:
  /// **'Enter 10-digit mobile or email'**
  String get identifierHint;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordHint;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot Password?'**
  String get forgotPassword;

  /// No description provided for @resetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get resetPasswordTitle;

  /// No description provided for @resetPasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your registered email address to receive a password reset link.'**
  String get resetPasswordSubtitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get emailLabel;

  /// No description provided for @sendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send Reset Link'**
  String get sendResetLink;

  /// No description provided for @resetEmailSent.
  ///
  /// In en, this message translates to:
  /// **'Password reset email sent. Please check your inbox.'**
  String get resetEmailSent;

  /// No description provided for @backToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to Login'**
  String get backToLogin;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get fieldRequired;

  /// No description provided for @invalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email address'**
  String get invalidEmail;

  /// No description provided for @invalidIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid mobile number or email'**
  String get invalidIdentifier;

  /// No description provided for @accountInactive.
  ///
  /// In en, this message translates to:
  /// **'Your account is inactive. Please contact Main Admin.'**
  String get accountInactive;

  /// No description provided for @loginFailed.
  ///
  /// In en, this message translates to:
  /// **'Login failed. Please check your credentials.'**
  String get loginFailed;

  /// No description provided for @roleMainAdmin.
  ///
  /// In en, this message translates to:
  /// **'Main Admin'**
  String get roleMainAdmin;

  /// No description provided for @roleCoAdmin.
  ///
  /// In en, this message translates to:
  /// **'Co-Admin'**
  String get roleCoAdmin;

  /// No description provided for @roleMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get roleMember;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// No description provided for @members.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// No description provided for @events.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get events;

  /// No description provided for @attendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get attendance;

  /// No description provided for @reports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reports;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @coAdminManagement.
  ///
  /// In en, this message translates to:
  /// **'Co-Admin Management'**
  String get coAdminManagement;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @gujarati.
  ///
  /// In en, this message translates to:
  /// **'Gujarati'**
  String get gujarati;

  /// No description provided for @selectLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select Language'**
  String get selectLanguage;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @logoutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Logout'**
  String get logoutConfirmTitle;

  /// No description provided for @logoutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to log out?'**
  String get logoutConfirmMessage;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @totalMembers.
  ///
  /// In en, this message translates to:
  /// **'Total Members'**
  String get totalMembers;

  /// No description provided for @activeMembers.
  ///
  /// In en, this message translates to:
  /// **'Active Members'**
  String get activeMembers;

  /// No description provided for @inactiveMembers.
  ///
  /// In en, this message translates to:
  /// **'Inactive Members'**
  String get inactiveMembers;

  /// No description provided for @upcomingEvent.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Event'**
  String get upcomingEvent;

  /// No description provided for @noUpcomingEvents.
  ///
  /// In en, this message translates to:
  /// **'No upcoming events yet'**
  String get noUpcomingEvents;

  /// No description provided for @quickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick Actions'**
  String get quickActions;

  /// No description provided for @addMember.
  ///
  /// In en, this message translates to:
  /// **'Add Member'**
  String get addMember;

  /// No description provided for @createEvent.
  ///
  /// In en, this message translates to:
  /// **'Create Event'**
  String get createEvent;

  /// No description provided for @takeAttendance.
  ///
  /// In en, this message translates to:
  /// **'Take Attendance'**
  String get takeAttendance;

  /// No description provided for @viewReports.
  ///
  /// In en, this message translates to:
  /// **'View Reports'**
  String get viewReports;

  /// No description provided for @backupRestore.
  ///
  /// In en, this message translates to:
  /// **'Backup & Restore'**
  String get backupRestore;

  /// No description provided for @activityLog.
  ///
  /// In en, this message translates to:
  /// **'Activity Log'**
  String get activityLog;

  /// No description provided for @comingInNextPhase.
  ///
  /// In en, this message translates to:
  /// **'Available in upcoming phase'**
  String get comingInNextPhase;

  /// No description provided for @myProfile.
  ///
  /// In en, this message translates to:
  /// **'My Profile'**
  String get myProfile;

  /// No description provided for @myAttendance.
  ///
  /// In en, this message translates to:
  /// **'My Attendance'**
  String get myAttendance;

  /// No description provided for @upcomingEvents.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Events'**
  String get upcomingEvents;

  /// No description provided for @mobileNumber.
  ///
  /// In en, this message translates to:
  /// **'Mobile Number'**
  String get mobileNumber;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullName;

  /// No description provided for @statusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get statusActive;

  /// No description provided for @statusInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get statusInactive;

  /// No description provided for @addCoAdmin.
  ///
  /// In en, this message translates to:
  /// **'Add Co-Admin'**
  String get addCoAdmin;

  /// No description provided for @createCoAdmin.
  ///
  /// In en, this message translates to:
  /// **'Create Co-Admin'**
  String get createCoAdmin;

  /// No description provided for @permissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissions;

  /// No description provided for @noCoAdminsFound.
  ///
  /// In en, this message translates to:
  /// **'No Co-Admins added yet'**
  String get noCoAdminsFound;

  /// No description provided for @coAdminCreated.
  ///
  /// In en, this message translates to:
  /// **'Co-Admin account created successfully'**
  String get coAdminCreated;

  /// No description provided for @permissionsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Permissions updated successfully'**
  String get permissionsUpdated;

  /// No description provided for @permAddMember.
  ///
  /// In en, this message translates to:
  /// **'Add Member'**
  String get permAddMember;

  /// No description provided for @permEditMember.
  ///
  /// In en, this message translates to:
  /// **'Edit Member'**
  String get permEditMember;

  /// No description provided for @permToggleMemberStatus.
  ///
  /// In en, this message translates to:
  /// **'Activate / Deactivate Member'**
  String get permToggleMemberStatus;

  /// No description provided for @permCreateEvent.
  ///
  /// In en, this message translates to:
  /// **'Create Event'**
  String get permCreateEvent;

  /// No description provided for @permEditEvent.
  ///
  /// In en, this message translates to:
  /// **'Edit Event'**
  String get permEditEvent;

  /// No description provided for @permCancelEvent.
  ///
  /// In en, this message translates to:
  /// **'Cancel Event'**
  String get permCancelEvent;

  /// No description provided for @permTakeAttendance.
  ///
  /// In en, this message translates to:
  /// **'Take Attendance'**
  String get permTakeAttendance;

  /// No description provided for @permViewReports.
  ///
  /// In en, this message translates to:
  /// **'View Reports'**
  String get permViewReports;

  /// No description provided for @permPrepareReminders.
  ///
  /// In en, this message translates to:
  /// **'Prepare WhatsApp Reminders'**
  String get permPrepareReminders;

  /// No description provided for @pastAttendanceAdminOnly.
  ///
  /// In en, this message translates to:
  /// **'Note: Editing past attendance is restricted to Main Admin only.'**
  String get pastAttendanceAdminOnly;

  /// No description provided for @sendPasswordReset.
  ///
  /// In en, this message translates to:
  /// **'Send Password Reset Email'**
  String get sendPasswordReset;

  /// No description provided for @firebaseNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Backend is not configured yet. Follow SETUP.md to connect your free Supabase project.'**
  String get firebaseNotConfigured;

  /// No description provided for @searchMembersHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name, #number, or mobile'**
  String get searchMembersHint;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @sortNumberAsc.
  ///
  /// In en, this message translates to:
  /// **'Number (1-9)'**
  String get sortNumberAsc;

  /// No description provided for @sortNumberDesc.
  ///
  /// In en, this message translates to:
  /// **'Number (9-1)'**
  String get sortNumberDesc;

  /// No description provided for @sortNameAsc.
  ///
  /// In en, this message translates to:
  /// **'Name (A-Z)'**
  String get sortNameAsc;

  /// No description provided for @noMembersFound.
  ///
  /// In en, this message translates to:
  /// **'No members found'**
  String get noMembersFound;

  /// No description provided for @memberNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Member #'**
  String get memberNumberLabel;

  /// No description provided for @notesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes (Optional)'**
  String get notesLabel;

  /// No description provided for @initialPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Initial Temporary Password'**
  String get initialPasswordLabel;

  /// No description provided for @editMember.
  ///
  /// In en, this message translates to:
  /// **'Edit Member'**
  String get editMember;

  /// No description provided for @memberDetails.
  ///
  /// In en, this message translates to:
  /// **'Member Details'**
  String get memberDetails;

  /// No description provided for @pickPhoto.
  ///
  /// In en, this message translates to:
  /// **'Select Profile Photo'**
  String get pickPhoto;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @gallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get gallery;

  /// No description provided for @activateMember.
  ///
  /// In en, this message translates to:
  /// **'Activate Member'**
  String get activateMember;

  /// No description provided for @deactivateMember.
  ///
  /// In en, this message translates to:
  /// **'Deactivate Member'**
  String get deactivateMember;

  /// No description provided for @confirmStatusChange.
  ///
  /// In en, this message translates to:
  /// **'Confirm Status Change'**
  String get confirmStatusChange;

  /// No description provided for @deactivateWarning.
  ///
  /// In en, this message translates to:
  /// **'Deactivating keeps all past attendance and reports intact, but disables login.'**
  String get deactivateWarning;

  /// No description provided for @memberSaved.
  ///
  /// In en, this message translates to:
  /// **'Member saved successfully'**
  String get memberSaved;

  /// No description provided for @duplicateMobileError.
  ///
  /// In en, this message translates to:
  /// **'A member with this mobile number already exists.'**
  String get duplicateMobileError;

  /// No description provided for @duplicateEmailError.
  ///
  /// In en, this message translates to:
  /// **'A member with this email already exists.'**
  String get duplicateEmailError;

  /// No description provided for @callMember.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get callMember;

  /// No description provided for @confirmCallTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Call'**
  String get confirmCallTitle;

  /// No description provided for @confirmCallMessage.
  ///
  /// In en, this message translates to:
  /// **'Open dialer to call'**
  String get confirmCallMessage;

  /// No description provided for @viewAttendanceHistory.
  ///
  /// In en, this message translates to:
  /// **'View Attendance History'**
  String get viewAttendanceHistory;

  /// No description provided for @excelImport.
  ///
  /// In en, this message translates to:
  /// **'Excel Import'**
  String get excelImport;

  /// No description provided for @pickExcelFile.
  ///
  /// In en, this message translates to:
  /// **'Select Excel File (.xlsx)'**
  String get pickExcelFile;

  /// No description provided for @columnMapping.
  ///
  /// In en, this message translates to:
  /// **'Column Mapping'**
  String get columnMapping;

  /// No description provided for @previewImport.
  ///
  /// In en, this message translates to:
  /// **'Preview Import'**
  String get previewImport;

  /// No description provided for @confirmImport.
  ///
  /// In en, this message translates to:
  /// **'Confirm Import'**
  String get confirmImport;

  /// No description provided for @rowStatusValid.
  ///
  /// In en, this message translates to:
  /// **'Valid'**
  String get rowStatusValid;

  /// No description provided for @rowStatusDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get rowStatusDuplicate;

  /// No description provided for @rowStatusInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid'**
  String get rowStatusInvalid;

  /// No description provided for @rowStatusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get rowStatusSkipped;

  /// No description provided for @importSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Summary'**
  String get importSummaryTitle;

  /// No description provided for @importedCount.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get importedCount;

  /// No description provided for @skippedCount.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get skippedCount;

  /// No description provided for @duplicateCount.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicateCount;

  /// No description provided for @invalidCount.
  ///
  /// In en, this message translates to:
  /// **'Invalid'**
  String get invalidCount;

  /// No description provided for @skipRow.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skipRow;

  /// No description provided for @includeRow.
  ///
  /// In en, this message translates to:
  /// **'Include'**
  String get includeRow;

  /// No description provided for @editRow.
  ///
  /// In en, this message translates to:
  /// **'Edit Row'**
  String get editRow;

  /// No description provided for @defaultImportPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Default Temporary Password for Imported Members'**
  String get defaultImportPasswordLabel;

  /// No description provided for @eventNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Event Name'**
  String get eventNameLabel;

  /// No description provided for @eventDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Event Date'**
  String get eventDateLabel;

  /// No description provided for @eventTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Event Time'**
  String get eventTimeLabel;

  /// No description provided for @eventVenueLabel.
  ///
  /// In en, this message translates to:
  /// **'Location / Venue'**
  String get eventVenueLabel;

  /// No description provided for @eventDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get eventDescriptionLabel;

  /// No description provided for @editEvent.
  ///
  /// In en, this message translates to:
  /// **'Edit Event'**
  String get editEvent;

  /// No description provided for @cancelEvent.
  ///
  /// In en, this message translates to:
  /// **'Cancel Event'**
  String get cancelEvent;

  /// No description provided for @confirmCancelEvent.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to cancel this event?'**
  String get confirmCancelEvent;

  /// No description provided for @eventSaved.
  ///
  /// In en, this message translates to:
  /// **'Event saved successfully'**
  String get eventSaved;

  /// No description provided for @noEventsFound.
  ///
  /// In en, this message translates to:
  /// **'No events found'**
  String get noEventsFound;

  /// No description provided for @statusPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get statusPlanned;

  /// No description provided for @statusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get statusCompleted;

  /// No description provided for @statusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get statusCancelled;

  /// No description provided for @attendanceNotStarted.
  ///
  /// In en, this message translates to:
  /// **'Not Started'**
  String get attendanceNotStarted;

  /// No description provided for @attendanceInProgress.
  ///
  /// In en, this message translates to:
  /// **'In Progress'**
  String get attendanceInProgress;

  /// No description provided for @attendanceCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get attendanceCompleted;

  /// No description provided for @presentOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get presentOnline;

  /// No description provided for @presentOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get presentOffline;

  /// No description provided for @statusPresent.
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get statusPresent;

  /// No description provided for @statusAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get statusAbsent;

  /// No description provided for @statusLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get statusLeave;

  /// No description provided for @saveProgress.
  ///
  /// In en, this message translates to:
  /// **'Save Progress'**
  String get saveProgress;

  /// No description provided for @completeAttendance.
  ///
  /// In en, this message translates to:
  /// **'Complete Attendance'**
  String get completeAttendance;

  /// No description provided for @attendanceSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance Summary'**
  String get attendanceSummaryTitle;

  /// No description provided for @attendanceSaved.
  ///
  /// In en, this message translates to:
  /// **'Attendance saved successfully'**
  String get attendanceSaved;

  /// No description provided for @editAttendanceReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason for Editing Past Attendance (Required)'**
  String get editAttendanceReasonLabel;

  /// No description provided for @editPastAttendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Past Attendance'**
  String get editPastAttendanceTitle;

  /// No description provided for @noAttendanceHistory.
  ///
  /// In en, this message translates to:
  /// **'No attendance records yet'**
  String get noAttendanceHistory;

  /// No description provided for @sendReminder.
  ///
  /// In en, this message translates to:
  /// **'Send Reminder'**
  String get sendReminder;

  /// No description provided for @whatsappConsent.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp Opt-in Consent'**
  String get whatsappConsent;

  /// No description provided for @consentGranted.
  ///
  /// In en, this message translates to:
  /// **'Consented'**
  String get consentGranted;

  /// No description provided for @consentNotGranted.
  ///
  /// In en, this message translates to:
  /// **'Not Consented'**
  String get consentNotGranted;

  /// No description provided for @consentMethodLabel.
  ///
  /// In en, this message translates to:
  /// **'Consent Method'**
  String get consentMethodLabel;

  /// No description provided for @consentInPerson.
  ///
  /// In en, this message translates to:
  /// **'In-Person'**
  String get consentInPerson;

  /// No description provided for @consentWritten.
  ///
  /// In en, this message translates to:
  /// **'Written Form'**
  String get consentWritten;

  /// No description provided for @consentApp.
  ///
  /// In en, this message translates to:
  /// **'Member App'**
  String get consentApp;

  /// No description provided for @consentWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get consentWithdrawn;

  /// No description provided for @updateConsent.
  ///
  /// In en, this message translates to:
  /// **'Update WhatsApp Consent'**
  String get updateConsent;

  /// No description provided for @consentNotice.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp reminders are only prepared for members who have opted in.'**
  String get consentNotice;

  /// No description provided for @reminderAudience.
  ///
  /// In en, this message translates to:
  /// **'Reminder Audience'**
  String get reminderAudience;

  /// No description provided for @selectTemplate.
  ///
  /// In en, this message translates to:
  /// **'Select Message Template'**
  String get selectTemplate;

  /// No description provided for @templateNewEvent.
  ///
  /// In en, this message translates to:
  /// **'New Event Announcement'**
  String get templateNewEvent;

  /// No description provided for @templateReminder.
  ///
  /// In en, this message translates to:
  /// **'Event Reminder'**
  String get templateReminder;

  /// No description provided for @templateAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent Member Message'**
  String get templateAbsent;

  /// No description provided for @templateChanged.
  ///
  /// In en, this message translates to:
  /// **'Event Schedule/Venue Changed'**
  String get templateChanged;

  /// No description provided for @templateCancelled.
  ///
  /// In en, this message translates to:
  /// **'Event Cancelled'**
  String get templateCancelled;

  /// No description provided for @messagePreview.
  ///
  /// In en, this message translates to:
  /// **'Message Preview'**
  String get messagePreview;

  /// No description provided for @openWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'Open WhatsApp'**
  String get openWhatsapp;

  /// No description provided for @statusWhatsappOpened.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp Opened (Pending to Send)'**
  String get statusWhatsappOpened;

  /// No description provided for @whatsappManualNote.
  ///
  /// In en, this message translates to:
  /// **'Final Send action must be completed inside WhatsApp.'**
  String get whatsappManualNote;

  /// No description provided for @absentMembers.
  ///
  /// In en, this message translates to:
  /// **'Absent Members'**
  String get absentMembers;

  /// No description provided for @noAbsentMembers.
  ///
  /// In en, this message translates to:
  /// **'No absent members for this event'**
  String get noAbsentMembers;

  /// No description provided for @callNext.
  ///
  /// In en, this message translates to:
  /// **'Call Next'**
  String get callNext;

  /// No description provided for @attendanceDashboard.
  ///
  /// In en, this message translates to:
  /// **'Attendance Dashboard'**
  String get attendanceDashboard;

  /// No description provided for @attendancePercentage.
  ///
  /// In en, this message translates to:
  /// **'Attendance %'**
  String get attendancePercentage;

  /// No description provided for @eventWiseReport.
  ///
  /// In en, this message translates to:
  /// **'Event-wise Report'**
  String get eventWiseReport;

  /// No description provided for @memberWiseReport.
  ///
  /// In en, this message translates to:
  /// **'Member-wise Report'**
  String get memberWiseReport;

  /// No description provided for @dateRange.
  ///
  /// In en, this message translates to:
  /// **'Date Range'**
  String get dateRange;

  /// No description provided for @thisMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get thisMonth;

  /// No description provided for @thisYear.
  ///
  /// In en, this message translates to:
  /// **'This Year'**
  String get thisYear;

  /// No description provided for @customRange.
  ///
  /// In en, this message translates to:
  /// **'Custom Range'**
  String get customRange;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get exportPdf;

  /// No description provided for @exportExcel.
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get exportExcel;

  /// No description provided for @exportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get exportCsv;

  /// No description provided for @noActivityLogs.
  ///
  /// In en, this message translates to:
  /// **'No activity logs yet'**
  String get noActivityLogs;

  /// No description provided for @recentEvents.
  ///
  /// In en, this message translates to:
  /// **'Recent Events'**
  String get recentEvents;

  /// No description provided for @lastAttendance.
  ///
  /// In en, this message translates to:
  /// **'Last Attendance'**
  String get lastAttendance;

  /// No description provided for @googleDriveAccount.
  ///
  /// In en, this message translates to:
  /// **'Mandal Google Drive Account'**
  String get googleDriveAccount;

  /// No description provided for @connectGoogleDrive.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Mandal Google Drive'**
  String get connectGoogleDrive;

  /// No description provided for @disconnectGoogleDrive.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Google Drive'**
  String get disconnectGoogleDrive;

  /// No description provided for @createBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Create Manual Backup Now'**
  String get createBackupNow;

  /// No description provided for @backupSuccess.
  ///
  /// In en, this message translates to:
  /// **'Backup uploaded to Google Drive successfully'**
  String get backupSuccess;

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'Backup failed. Please check connection and permissions.'**
  String get backupFailed;

  /// No description provided for @availableBackups.
  ///
  /// In en, this message translates to:
  /// **'Available Drive Backups'**
  String get availableBackups;

  /// No description provided for @noBackupsFound.
  ///
  /// In en, this message translates to:
  /// **'No backups found in Google Drive'**
  String get noBackupsFound;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreBackup;

  /// No description provided for @restoreWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Data Restore'**
  String get restoreWarningTitle;

  /// No description provided for @restoreWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Restoring will overwrite current Firestore data with this backup. A safety backup of current data will be created first. Continue?'**
  String get restoreWarningMessage;

  /// No description provided for @restoreSuccess.
  ///
  /// In en, this message translates to:
  /// **'Backup restored and verified successfully'**
  String get restoreSuccess;

  /// No description provided for @backupScopeNote.
  ///
  /// In en, this message translates to:
  /// **'Includes Firestore collections & photo URLs. Firebase Auth passwords are managed securely by Firebase Authentication.'**
  String get backupScopeNote;

  /// No description provided for @jaySwaminarayan.
  ///
  /// In en, this message translates to:
  /// **'|| Jay Swaminarayan ||'**
  String get jaySwaminarayan;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get changePassword;

  /// No description provided for @newPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPasswordLabel;

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get confirmPasswordLabel;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @passwordChangedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password updated successfully'**
  String get passwordChangedSuccess;

  /// No description provided for @totalCoAdmins.
  ///
  /// In en, this message translates to:
  /// **'Co-Admins'**
  String get totalCoAdmins;

  /// No description provided for @latestActivity.
  ///
  /// In en, this message translates to:
  /// **'Latest Activity'**
  String get latestActivity;

  /// No description provided for @addressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address (Optional)'**
  String get addressLabel;

  /// No description provided for @dobLabel.
  ///
  /// In en, this message translates to:
  /// **'Date of Birth (Optional)'**
  String get dobLabel;

  /// No description provided for @genderLabel.
  ///
  /// In en, this message translates to:
  /// **'Gender (Optional)'**
  String get genderLabel;

  /// No description provided for @joinDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Join Date'**
  String get joinDateLabel;

  /// No description provided for @attendedCount.
  ///
  /// In en, this message translates to:
  /// **'Attended'**
  String get attendedCount;

  /// No description provided for @missedCount.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get missedCount;

  /// No description provided for @yourAttendance.
  ///
  /// In en, this message translates to:
  /// **'Your Attendance'**
  String get yourAttendance;

  /// No description provided for @aboutMandal.
  ///
  /// In en, this message translates to:
  /// **'About Mandal'**
  String get aboutMandal;

  /// No description provided for @consentPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get consentPending;

  /// No description provided for @chatTitle.
  ///
  /// In en, this message translates to:
  /// **'Private Chat'**
  String get chatTitle;

  /// No description provided for @chatInboxTitle.
  ///
  /// In en, this message translates to:
  /// **'Member Chats'**
  String get chatInboxTitle;

  /// No description provided for @chatWithMandal.
  ///
  /// In en, this message translates to:
  /// **'Chat with Mandal'**
  String get chatWithMandal;

  /// No description provided for @chatEmptyInbox.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get chatEmptyInbox;

  /// No description provided for @chatEmptyMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages yet. Say Jay Swaminarayan!'**
  String get chatEmptyMessages;

  /// No description provided for @chatSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by member name or number...'**
  String get chatSearchHint;

  /// No description provided for @chatTypeMessage.
  ///
  /// In en, this message translates to:
  /// **'Type a message...'**
  String get chatTypeMessage;

  /// No description provided for @chatSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get chatSend;

  /// No description provided for @chatSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send message'**
  String get chatSendFailed;

  /// No description provided for @chatReadOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'View-only access. You do not have permission to reply.'**
  String get chatReadOnlyNotice;

  /// No description provided for @chatBroadcastTitle.
  ///
  /// In en, this message translates to:
  /// **'Broadcast Message'**
  String get chatBroadcastTitle;

  /// No description provided for @chatBroadcastSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sent privately to each member\'s 1-to-1 chat'**
  String get chatBroadcastSubtitle;

  /// No description provided for @chatBroadcastTitleOptional.
  ///
  /// In en, this message translates to:
  /// **'Title (Optional)'**
  String get chatBroadcastTitleOptional;

  /// No description provided for @chatBroadcastMessageLabel.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get chatBroadcastMessageLabel;

  /// No description provided for @chatBroadcastAllActive.
  ///
  /// In en, this message translates to:
  /// **'All Active Members'**
  String get chatBroadcastAllActive;

  /// No description provided for @chatBroadcastSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected Members'**
  String get chatBroadcastSelected;

  /// No description provided for @chatBroadcastConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Broadcast'**
  String get chatBroadcastConfirmTitle;

  /// No description provided for @chatBroadcastConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Send this private message to {count} active member(s)?'**
  String chatBroadcastConfirmBody(int count);

  /// No description provided for @chatBroadcastSent.
  ///
  /// In en, this message translates to:
  /// **'Broadcast sent to {count} member(s)'**
  String chatBroadcastSent(int count);

  /// No description provided for @chatNewConversation.
  ///
  /// In en, this message translates to:
  /// **'Start Chat'**
  String get chatNewConversation;

  /// No description provided for @chatSelectMember.
  ///
  /// In en, this message translates to:
  /// **'Select Member'**
  String get chatSelectMember;

  /// No description provided for @chatBroadcastBadge.
  ///
  /// In en, this message translates to:
  /// **'Broadcast'**
  String get chatBroadcastBadge;

  /// No description provided for @chatEventBadge.
  ///
  /// In en, this message translates to:
  /// **'Event'**
  String get chatEventBadge;

  /// No description provided for @chatReminderBadge.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get chatReminderBadge;

  /// No description provided for @permViewMemberChats.
  ///
  /// In en, this message translates to:
  /// **'View Member Chats'**
  String get permViewMemberChats;

  /// No description provided for @permReplyToMemberChats.
  ///
  /// In en, this message translates to:
  /// **'Reply to Member Chats'**
  String get permReplyToMemberChats;

  /// No description provided for @permSendChatBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Send Chat Broadcast'**
  String get permSendChatBroadcast;

  /// No description provided for @pushNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Push Notifications'**
  String get pushNotificationsTitle;

  /// No description provided for @pushStatusGranted.
  ///
  /// In en, this message translates to:
  /// **'Enabled — you will receive event and chat alerts'**
  String get pushStatusGranted;

  /// No description provided for @pushStatusDenied.
  ///
  /// In en, this message translates to:
  /// **'Permission denied — enable notifications in device settings'**
  String get pushStatusDenied;

  /// No description provided for @pushStatusDisabled.
  ///
  /// In en, this message translates to:
  /// **'Notifications not enabled yet'**
  String get pushStatusDisabled;

  /// No description provided for @pushStatusUnconfigured.
  ///
  /// In en, this message translates to:
  /// **'Push service not configured on this build'**
  String get pushStatusUnconfigured;

  /// No description provided for @enableNotifications.
  ///
  /// In en, this message translates to:
  /// **'Enable Notifications'**
  String get enableNotifications;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'gu'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'gu':
      return AppLocalizationsGu();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}

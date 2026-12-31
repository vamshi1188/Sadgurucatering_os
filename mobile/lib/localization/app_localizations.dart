import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_te.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'localization/app_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('te'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Sadguru Catering OS'**
  String get appName;

  /// No description provided for @welcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get welcome;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @telugu.
  ///
  /// In en, this message translates to:
  /// **'Telugu'**
  String get telugu;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'No data available'**
  String get noData;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @enterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get enterPassword;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @enterUsername.
  ///
  /// In en, this message translates to:
  /// **'Enter your username'**
  String get enterUsername;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// No description provided for @invalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid username or password.'**
  String get invalidCredentials;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// No description provided for @passwordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get passwordMismatch;

  /// No description provided for @passwordMinLength.
  ///
  /// In en, this message translates to:
  /// **'Use a password between 12 and 72 bytes.'**
  String get passwordMinLength;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully.'**
  String get passwordChanged;

  /// No description provided for @userManagement.
  ///
  /// In en, this message translates to:
  /// **'User Management'**
  String get userManagement;

  /// No description provided for @createUser.
  ///
  /// In en, this message translates to:
  /// **'Create user'**
  String get createUser;

  /// No description provided for @editUser.
  ///
  /// In en, this message translates to:
  /// **'Edit user'**
  String get editUser;

  /// No description provided for @role.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get role;

  /// No description provided for @ownerRole.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get ownerRole;

  /// No description provided for @supervisorRole.
  ///
  /// In en, this message translates to:
  /// **'Supervisor'**
  String get supervisorRole;

  /// No description provided for @accountStatus.
  ///
  /// In en, this message translates to:
  /// **'Account status'**
  String get accountStatus;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @inactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get inactive;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @deleteUser.
  ///
  /// In en, this message translates to:
  /// **'Delete user'**
  String get deleteUser;

  /// No description provided for @deleteUserConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this user?'**
  String get deleteUserConfirmation;

  /// No description provided for @noUsers.
  ///
  /// In en, this message translates to:
  /// **'No users available'**
  String get noUsers;

  /// No description provided for @userCreated.
  ///
  /// In en, this message translates to:
  /// **'User created successfully.'**
  String get userCreated;

  /// No description provided for @userUpdated.
  ///
  /// In en, this message translates to:
  /// **'User updated successfully.'**
  String get userUpdated;

  /// No description provided for @userDeleted.
  ///
  /// In en, this message translates to:
  /// **'User deleted successfully.'**
  String get userDeleted;

  /// No description provided for @temporaryPassword.
  ///
  /// In en, this message translates to:
  /// **'Temporary password'**
  String get temporaryPassword;

  /// No description provided for @currentUser.
  ///
  /// In en, this message translates to:
  /// **'Signed-in account'**
  String get currentUser;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// No description provided for @events.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get events;

  /// No description provided for @finance.
  ///
  /// In en, this message translates to:
  /// **'Finance'**
  String get finance;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @networkError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t connect to the server. Check your connection and try again.'**
  String get networkError;

  /// No description provided for @timeoutError.
  ///
  /// In en, this message translates to:
  /// **'The request took too long. Please try again.'**
  String get timeoutError;

  /// No description provided for @unauthorizedError.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get unauthorizedError;

  /// No description provided for @forbiddenError.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to perform this action.'**
  String get forbiddenError;

  /// No description provided for @notFoundError.
  ///
  /// In en, this message translates to:
  /// **'The requested resource was not found.'**
  String get notFoundError;

  /// No description provided for @validationError.
  ///
  /// In en, this message translates to:
  /// **'Please check your input and try again.'**
  String get validationError;

  /// No description provided for @serverError.
  ///
  /// In en, this message translates to:
  /// **'The server is temporarily unavailable. Please try again.'**
  String get serverError;

  /// No description provided for @unknownError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get unknownError;

  /// No description provided for @totalEvents.
  ///
  /// In en, this message translates to:
  /// **'Total Events'**
  String get totalEvents;

  /// No description provided for @upcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get upcoming;

  /// No description provided for @running.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get running;

  /// No description provided for @completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// No description provided for @totalIncome.
  ///
  /// In en, this message translates to:
  /// **'Total Income'**
  String get totalIncome;

  /// No description provided for @totalExpenses.
  ///
  /// In en, this message translates to:
  /// **'Total Expenses'**
  String get totalExpenses;

  /// No description provided for @profit.
  ///
  /// In en, this message translates to:
  /// **'Profit'**
  String get profit;

  /// No description provided for @eventsList.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get eventsList;

  /// No description provided for @noEvents.
  ///
  /// In en, this message translates to:
  /// **'No events available'**
  String get noEvents;

  /// No description provided for @guests.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get guests;

  /// No description provided for @venue.
  ///
  /// In en, this message translates to:
  /// **'Venue'**
  String get venue;

  /// No description provided for @income.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get income;

  /// No description provided for @expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get expenses;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @thisWeek.
  ///
  /// In en, this message translates to:
  /// **'This Week'**
  String get thisWeek;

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

  /// No description provided for @upcomingEvents.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Events'**
  String get upcomingEvents;

  /// No description provided for @financialPerformance.
  ///
  /// In en, this message translates to:
  /// **'Financial Performance'**
  String get financialPerformance;

  /// No description provided for @todaysOverview.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Overview'**
  String get todaysOverview;

  /// No description provided for @createEvent.
  ///
  /// In en, this message translates to:
  /// **'Create Event'**
  String get createEvent;

  /// No description provided for @createEventDescription.
  ///
  /// In en, this message translates to:
  /// **'Add the event details to create a new event.'**
  String get createEventDescription;

  /// No description provided for @eventTitle.
  ///
  /// In en, this message translates to:
  /// **'Event Title'**
  String get eventTitle;

  /// No description provided for @enterEventTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter event title'**
  String get enterEventTitle;

  /// No description provided for @eventDate.
  ///
  /// In en, this message translates to:
  /// **'Event Date'**
  String get eventDate;

  /// No description provided for @selectEventDate.
  ///
  /// In en, this message translates to:
  /// **'Select event date'**
  String get selectEventDate;

  /// No description provided for @enterVenue.
  ///
  /// In en, this message translates to:
  /// **'Enter venue'**
  String get enterVenue;

  /// No description provided for @enterGuestCount.
  ///
  /// In en, this message translates to:
  /// **'Enter guest count'**
  String get enterGuestCount;

  /// No description provided for @invalidGuestCount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid guest count.'**
  String get invalidGuestCount;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @errorCreatingEvent.
  ///
  /// In en, this message translates to:
  /// **'Unable to create the event. Please try again.'**
  String get errorCreatingEvent;

  /// No description provided for @eventDetails.
  ///
  /// In en, this message translates to:
  /// **'Event Details'**
  String get eventDetails;

  /// No description provided for @eventWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Event Workspace'**
  String get eventWorkspace;

  /// No description provided for @eventOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get eventOverview;

  /// No description provided for @profitability.
  ///
  /// In en, this message translates to:
  /// **'Profitability'**
  String get profitability;

  /// No description provided for @workspaceModuleComingSoon.
  ///
  /// In en, this message translates to:
  /// **'This workspace module will be available in a future release.'**
  String get workspaceModuleComingSoon;

  /// No description provided for @eventInformation.
  ///
  /// In en, this message translates to:
  /// **'Event Information'**
  String get eventInformation;

  /// No description provided for @eventRecord.
  ///
  /// In en, this message translates to:
  /// **'Event Record'**
  String get eventRecord;

  /// No description provided for @eventNotFound.
  ///
  /// In en, this message translates to:
  /// **'Event not found.'**
  String get eventNotFound;

  /// No description provided for @eventId.
  ///
  /// In en, this message translates to:
  /// **'Event ID'**
  String get eventId;

  /// No description provided for @createdAt.
  ///
  /// In en, this message translates to:
  /// **'Created At'**
  String get createdAt;

  /// No description provided for @updatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated At'**
  String get updatedAt;

  /// No description provided for @startEvent.
  ///
  /// In en, this message translates to:
  /// **'Start Event'**
  String get startEvent;

  /// No description provided for @completeEvent.
  ///
  /// In en, this message translates to:
  /// **'Complete Event'**
  String get completeEvent;

  /// No description provided for @updatingEventStatus.
  ///
  /// In en, this message translates to:
  /// **'Updating event status...'**
  String get updatingEventStatus;

  /// No description provided for @errorUpdatingEventStatus.
  ///
  /// In en, this message translates to:
  /// **'Unable to update event status.'**
  String get errorUpdatingEventStatus;

  /// No description provided for @deleteEvent.
  ///
  /// In en, this message translates to:
  /// **'Delete Event'**
  String get deleteEvent;

  /// No description provided for @deleteEventConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this event?'**
  String get deleteEventConfirmation;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deletingEvent.
  ///
  /// In en, this message translates to:
  /// **'Deleting event...'**
  String get deletingEvent;

  /// No description provided for @errorDeletingEvent.
  ///
  /// In en, this message translates to:
  /// **'Unable to delete event.'**
  String get errorDeletingEvent;

  /// No description provided for @addIncome.
  ///
  /// In en, this message translates to:
  /// **'Add Income'**
  String get addIncome;

  /// No description provided for @noIncomeRecords.
  ///
  /// In en, this message translates to:
  /// **'No income records'**
  String get noIncomeRecords;

  /// No description provided for @incomeDetails.
  ///
  /// In en, this message translates to:
  /// **'Income Details'**
  String get incomeDetails;

  /// No description provided for @amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @deleteIncome.
  ///
  /// In en, this message translates to:
  /// **'Delete Income'**
  String get deleteIncome;

  /// No description provided for @deleteIncomeConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this income?'**
  String get deleteIncomeConfirmation;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @requiredDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter a description'**
  String get requiredDescription;

  /// No description provided for @invalidDescription.
  ///
  /// In en, this message translates to:
  /// **'Description must be 255 characters or fewer'**
  String get invalidDescription;

  /// No description provided for @invalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get invalidAmount;

  /// No description provided for @addExpense.
  ///
  /// In en, this message translates to:
  /// **'Add Expense'**
  String get addExpense;

  /// No description provided for @noExpenseRecords.
  ///
  /// In en, this message translates to:
  /// **'No expense records'**
  String get noExpenseRecords;

  /// No description provided for @deleteExpense.
  ///
  /// In en, this message translates to:
  /// **'Delete Expense'**
  String get deleteExpense;

  /// No description provided for @deleteExpenseConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this expense?'**
  String get deleteExpenseConfirmation;

  /// No description provided for @netProfit.
  ///
  /// In en, this message translates to:
  /// **'Net Profit'**
  String get netProfit;

  /// No description provided for @financePeriod.
  ///
  /// In en, this message translates to:
  /// **'Finance period'**
  String get financePeriod;

  /// No description provided for @last30Days.
  ///
  /// In en, this message translates to:
  /// **'Last 30 Days'**
  String get last30Days;

  /// No description provided for @customRange.
  ///
  /// In en, this message translates to:
  /// **'Custom Range'**
  String get customRange;

  /// No description provided for @allTime.
  ///
  /// In en, this message translates to:
  /// **'All Time'**
  String get allTime;

  /// No description provided for @eventFinancialBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Event-wise Breakdown'**
  String get eventFinancialBreakdown;

  /// No description provided for @recentTransactions.
  ///
  /// In en, this message translates to:
  /// **'Recent Transactions'**
  String get recentTransactions;

  /// No description provided for @noFinanceEvents.
  ///
  /// In en, this message translates to:
  /// **'No financial activity for this period'**
  String get noFinanceEvents;

  /// No description provided for @noFinanceTransactions.
  ///
  /// In en, this message translates to:
  /// **'No transactions for this period'**
  String get noFinanceTransactions;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load More'**
  String get loadMore;

  /// No description provided for @applicationSection.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get applicationSection;

  /// No description provided for @preferencesSection.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferencesSection;

  /// No description provided for @supportSection.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get supportSection;

  /// No description provided for @administrationSection.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get administrationSection;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @build.
  ///
  /// In en, this message translates to:
  /// **'Build'**
  String get build;

  /// No description provided for @appVersionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Version information unavailable'**
  String get appVersionUnavailable;

  /// No description provided for @shareApp.
  ///
  /// In en, this message translates to:
  /// **'Share App'**
  String get shareApp;

  /// No description provided for @shareAppDescription.
  ///
  /// In en, this message translates to:
  /// **'Share the installable application'**
  String get shareAppDescription;

  /// No description provided for @shareAppUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The app package is unavailable and no distribution link is configured.'**
  String get shareAppUnavailable;

  /// No description provided for @shareAppFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to open the share sheet. Please try again.'**
  String get shareAppFailed;

  /// No description provided for @contactSupport.
  ///
  /// In en, this message translates to:
  /// **'Contact Support'**
  String get contactSupport;

  /// No description provided for @supportEmailSubject.
  ///
  /// In en, this message translates to:
  /// **'Sadguru Catering OS support'**
  String get supportEmailSubject;

  /// No description provided for @supportEmailBody.
  ///
  /// In en, this message translates to:
  /// **'Hello, I need help with Sadguru Catering OS.'**
  String get supportEmailBody;

  /// No description provided for @supportEmailUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No email app is available on this device.'**
  String get supportEmailUnavailable;

  /// No description provided for @aboutApp.
  ///
  /// In en, this message translates to:
  /// **'About Sadguru Catering OS'**
  String get aboutApp;

  /// No description provided for @aboutDescription.
  ///
  /// In en, this message translates to:
  /// **'Sadguru Catering OS helps manage catering events, finances, and business operations.'**
  String get aboutDescription;

  /// No description provided for @workers.
  ///
  /// In en, this message translates to:
  /// **'Workers'**
  String get workers;

  /// No description provided for @addWorker.
  ///
  /// In en, this message translates to:
  /// **'Add worker'**
  String get addWorker;

  /// No description provided for @editWorker.
  ///
  /// In en, this message translates to:
  /// **'Edit worker'**
  String get editWorker;

  /// No description provided for @workerDirectory.
  ///
  /// In en, this message translates to:
  /// **'Worker directory'**
  String get workerDirectory;

  /// No description provided for @workerName.
  ///
  /// In en, this message translates to:
  /// **'Worker name'**
  String get workerName;

  /// No description provided for @workerProfile.
  ///
  /// In en, this message translates to:
  /// **'Worker profile'**
  String get workerProfile;

  /// No description provided for @searchWorkers.
  ///
  /// In en, this message translates to:
  /// **'Search workers'**
  String get searchWorkers;

  /// No description provided for @workerHint.
  ///
  /// In en, this message translates to:
  /// **'Name, phone or role'**
  String get workerHint;

  /// No description provided for @workerRole.
  ///
  /// In en, this message translates to:
  /// **'Default role (optional)'**
  String get workerRole;

  /// No description provided for @workerPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone number (optional)'**
  String get workerPhone;

  /// No description provided for @roleHint.
  ///
  /// In en, this message translates to:
  /// **'Cook, helper, driver'**
  String get roleHint;

  /// No description provided for @workerRegistered.
  ///
  /// In en, this message translates to:
  /// **'Worker registered successfully'**
  String get workerRegistered;

  /// No description provided for @workerUpdated.
  ///
  /// In en, this message translates to:
  /// **'Worker updated successfully'**
  String get workerUpdated;

  /// No description provided for @workerInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive workers cannot be assigned to new events.'**
  String get workerInactive;

  /// No description provided for @selectWorker.
  ///
  /// In en, this message translates to:
  /// **'Select worker'**
  String get selectWorker;

  /// No description provided for @activeOnly.
  ///
  /// In en, this message translates to:
  /// **'Active workers only'**
  String get activeOnly;

  /// No description provided for @alreadyAssigned.
  ///
  /// In en, this message translates to:
  /// **'Already assigned'**
  String get alreadyAssigned;

  /// No description provided for @workerCount.
  ///
  /// In en, this message translates to:
  /// **'{count} workers'**
  String workerCount(int count);

  /// No description provided for @workerRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get workerRequired;

  /// No description provided for @maxCharacters.
  ///
  /// In en, this message translates to:
  /// **'Use at most {count} characters'**
  String maxCharacters(int count);

  /// No description provided for @noWorkers.
  ///
  /// In en, this message translates to:
  /// **'No workers found'**
  String get noWorkers;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @workPeriod.
  ///
  /// In en, this message translates to:
  /// **'Reporting period'**
  String get workPeriod;

  /// No description provided for @lastWeek.
  ///
  /// In en, this message translates to:
  /// **'Last week'**
  String get lastWeek;

  /// No description provided for @lastMonth.
  ///
  /// In en, this message translates to:
  /// **'Last month'**
  String get lastMonth;

  /// No description provided for @lastYear.
  ///
  /// In en, this message translates to:
  /// **'Last year'**
  String get lastYear;

  /// No description provided for @workDates.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String workDates(String start, String end);

  /// No description provided for @workFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get workFilter;

  /// No description provided for @workSort.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get workSort;

  /// No description provided for @workAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get workAll;

  /// No description provided for @workEarned.
  ///
  /// In en, this message translates to:
  /// **'Confirmed earnings'**
  String get workEarned;

  /// No description provided for @workPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid against these assignments'**
  String get workPaid;

  /// No description provided for @workOwed.
  ///
  /// In en, this message translates to:
  /// **'Still due for these assignments'**
  String get workOwed;

  /// No description provided for @workCash.
  ///
  /// In en, this message translates to:
  /// **'Payments by payment date'**
  String get workCash;

  /// No description provided for @workLifetime.
  ///
  /// In en, this message translates to:
  /// **'All-time outstanding'**
  String get workLifetime;

  /// No description provided for @workDetails.
  ///
  /// In en, this message translates to:
  /// **'Report details'**
  String get workDetails;

  /// No description provided for @workScope.
  ///
  /// In en, this message translates to:
  /// **'Earnings use event dates. Balances include all payments recorded to date. Work counts use confirmed wages for events through today.'**
  String get workScope;

  /// No description provided for @workRegistered.
  ///
  /// In en, this message translates to:
  /// **'Registered workers'**
  String get workRegistered;

  /// No description provided for @workAssigned.
  ///
  /// In en, this message translates to:
  /// **'Assigned workers'**
  String get workAssigned;

  /// No description provided for @workConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Workers who worked'**
  String get workConfirmed;

  /// No description provided for @assignedEvents.
  ///
  /// In en, this message translates to:
  /// **'Assigned events'**
  String get assignedEvents;

  /// No description provided for @workedEvents.
  ///
  /// In en, this message translates to:
  /// **'Events worked'**
  String get workedEvents;

  /// No description provided for @workAssignments.
  ///
  /// In en, this message translates to:
  /// **'Assignments'**
  String get workAssignments;

  /// No description provided for @workConfirmedCount.
  ///
  /// In en, this message translates to:
  /// **'Confirmed assignments'**
  String get workConfirmedCount;

  /// No description provided for @workAgreed.
  ///
  /// In en, this message translates to:
  /// **'Agreed wages'**
  String get workAgreed;

  /// No description provided for @workUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Unconfirmed wages'**
  String get workUnconfirmed;

  /// No description provided for @workOpen.
  ///
  /// In en, this message translates to:
  /// **'Unconfirmed assignments'**
  String get workOpen;

  /// No description provided for @workAgreedOpen.
  ///
  /// In en, this message translates to:
  /// **'Agreed, awaiting confirmation'**
  String get workAgreedOpen;

  /// No description provided for @workAverage.
  ///
  /// In en, this message translates to:
  /// **'Average per confirmed assignment'**
  String get workAverage;

  /// No description provided for @workHighest.
  ///
  /// In en, this message translates to:
  /// **'Highest event wage'**
  String get workHighest;

  /// No description provided for @workOutstanding.
  ///
  /// In en, this message translates to:
  /// **'Outstanding wages'**
  String get workOutstanding;

  /// No description provided for @workRankings.
  ///
  /// In en, this message translates to:
  /// **'Top workers'**
  String get workRankings;

  /// No description provided for @workTop.
  ///
  /// In en, this message translates to:
  /// **'Top {count}'**
  String workTop(int count);

  /// No description provided for @workLimit.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get workLimit;

  /// No description provided for @workAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Earnings trends'**
  String get workAnalytics;

  /// No description provided for @workActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get workActivity;

  /// No description provided for @workOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest outstanding event'**
  String get workOldest;

  /// No description provided for @workUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid assignments'**
  String get workUnpaid;

  /// No description provided for @workPartial.
  ///
  /// In en, this message translates to:
  /// **'Partially paid assignments'**
  String get workPartial;

  /// No description provided for @workHistory.
  ///
  /// In en, this message translates to:
  /// **'Event history'**
  String get workHistory;

  /// No description provided for @workRegisteredOn.
  ///
  /// In en, this message translates to:
  /// **'Registered on {date}'**
  String workRegisteredOn(String date);

  /// No description provided for @workStale.
  ///
  /// In en, this message translates to:
  /// **'These figures may be out of date. Refresh before making changes.'**
  String get workStale;

  /// No description provided for @workEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching records for this period'**
  String get workEmpty;

  /// No description provided for @workRank.
  ///
  /// In en, this message translates to:
  /// **'Rank {rank} · {name}'**
  String workRank(int rank, String name);

  /// No description provided for @workID.
  ///
  /// In en, this message translates to:
  /// **'Worker ID {id}'**
  String workID(int id);

  /// No description provided for @workProfileLink.
  ///
  /// In en, this message translates to:
  /// **'View profile'**
  String get workProfileLink;

  /// No description provided for @workDueLink.
  ///
  /// In en, this message translates to:
  /// **'View unpaid assignments'**
  String get workDueLink;

  /// No description provided for @workUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last activity {date}'**
  String workUpdated(String date);

  /// No description provided for @workNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed'**
  String get workNotConfirmed;

  /// No description provided for @workUnpaidStatus.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get workUnpaidStatus;

  /// No description provided for @workPartialStatus.
  ///
  /// In en, this message translates to:
  /// **'Partial'**
  String get workPartialStatus;

  /// No description provided for @workPaidStatus.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get workPaidStatus;

  /// No description provided for @workSign.
  ///
  /// In en, this message translates to:
  /// **'Record a payment that has already been made. This does not transfer money.'**
  String get workSign;

  /// No description provided for @workRecord.
  ///
  /// In en, this message translates to:
  /// **'Record payment'**
  String get workRecord;

  /// No description provided for @workPay.
  ///
  /// In en, this message translates to:
  /// **'Record worker payment'**
  String get workPay;

  /// No description provided for @workPaymentHistory.
  ///
  /// In en, this message translates to:
  /// **'Payment history'**
  String get workPaymentHistory;

  /// No description provided for @workTransaction.
  ///
  /// In en, this message translates to:
  /// **'Transaction ID'**
  String get workTransaction;

  /// No description provided for @workReference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get workReference;

  /// No description provided for @workRecorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded at'**
  String get workRecorded;

  /// No description provided for @workRequest.
  ///
  /// In en, this message translates to:
  /// **'Request ID'**
  String get workRequest;

  /// No description provided for @workRecorder.
  ///
  /// In en, this message translates to:
  /// **'Recorded by user'**
  String get workRecorder;

  /// No description provided for @workMethod.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get workMethod;

  /// No description provided for @workDate.
  ///
  /// In en, this message translates to:
  /// **'Payment date'**
  String get workDate;

  /// No description provided for @workDateValue.
  ///
  /// In en, this message translates to:
  /// **'Payment date {date}'**
  String workDateValue(String date);

  /// No description provided for @methodCash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get methodCash;

  /// No description provided for @methodUPI.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get methodUPI;

  /// No description provided for @methodBank.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer'**
  String get methodBank;

  /// No description provided for @methodOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get methodOther;

  /// No description provided for @workSuccess.
  ///
  /// In en, this message translates to:
  /// **'Payment recorded successfully'**
  String get workSuccess;

  /// No description provided for @workConfirmPayment.
  ///
  /// In en, this message translates to:
  /// **'Confirm payment record'**
  String get workConfirmPayment;

  /// No description provided for @workConfirmDetails.
  ///
  /// In en, this message translates to:
  /// **'{name}\n{amount} · {method}\n{date}\n\nConfirm this payment has already been made.'**
  String workConfirmDetails(
    String name,
    String amount,
    String method,
    String date,
  );

  /// No description provided for @workFull.
  ///
  /// In en, this message translates to:
  /// **'Use full balance'**
  String get workFull;

  /// No description provided for @workPaymentAmount.
  ///
  /// In en, this message translates to:
  /// **'Payment amount'**
  String get workPaymentAmount;

  /// No description provided for @workLimitAmount.
  ///
  /// In en, this message translates to:
  /// **'Payment cannot exceed {amount}'**
  String workLimitAmount(String amount);

  /// No description provided for @workPaidAlready.
  ///
  /// In en, this message translates to:
  /// **'Already paid'**
  String get workPaidAlready;

  /// No description provided for @workRefHint.
  ///
  /// In en, this message translates to:
  /// **'UPI reference or receipt'**
  String get workRefHint;

  /// No description provided for @workOptionalRef.
  ///
  /// In en, this message translates to:
  /// **'Reference (optional)'**
  String get workOptionalRef;

  /// No description provided for @workRecovery.
  ///
  /// In en, this message translates to:
  /// **'Unresolved payment'**
  String get workRecovery;

  /// No description provided for @workRecoveryHint.
  ///
  /// In en, this message translates to:
  /// **'This record may already exist. Do not pay again. Check history or retry only the original record.'**
  String get workRecoveryHint;

  /// No description provided for @workRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry original record'**
  String get workRetry;

  /// No description provided for @workCheck.
  ///
  /// In en, this message translates to:
  /// **'Check payment history'**
  String get workCheck;

  /// No description provided for @workStorage.
  ///
  /// In en, this message translates to:
  /// **'Cannot verify saved payment details. Recording is paused. Check again before continuing.'**
  String get workStorage;

  /// No description provided for @workReview.
  ///
  /// In en, this message translates to:
  /// **'Review payment'**
  String get workReview;

  /// No description provided for @workIntent.
  ///
  /// In en, this message translates to:
  /// **'Assignment {id} · {amount} · {date}'**
  String workIntent(int id, String amount, String date);

  /// No description provided for @workRejected.
  ///
  /// In en, this message translates to:
  /// **'Payment was not recorded. Review the current balance.'**
  String get workRejected;

  /// No description provided for @workHold.
  ///
  /// In en, this message translates to:
  /// **'Resolve the pending payment before editing assignments.'**
  String get workHold;

  /// No description provided for @workAssignedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Worker assigned successfully'**
  String get workAssignedSuccess;

  /// No description provided for @workEditedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Worker assignment updated successfully'**
  String get workEditedSuccess;

  /// No description provided for @assignWorker.
  ///
  /// In en, this message translates to:
  /// **'Assign worker'**
  String get assignWorker;

  /// No description provided for @workSearchAssigned.
  ///
  /// In en, this message translates to:
  /// **'Search assigned workers'**
  String get workSearchAssigned;

  /// No description provided for @workSearchCount.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total} workers'**
  String workSearchCount(int shown, int total);

  /// No description provided for @workWageWarning.
  ///
  /// In en, this message translates to:
  /// **'{count} unconfirmed assignments are excluded from earnings and balances.'**
  String workWageWarning(int count);

  /// No description provided for @workNoneAssigned.
  ///
  /// In en, this message translates to:
  /// **'No workers assigned to this event'**
  String get workNoneAssigned;

  /// No description provided for @workWages.
  ///
  /// In en, this message translates to:
  /// **'Worker wages'**
  String get workWages;

  /// No description provided for @workEditAssignment.
  ///
  /// In en, this message translates to:
  /// **'Edit assignment'**
  String get workEditAssignment;

  /// No description provided for @workConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm wages'**
  String get workConfirm;

  /// No description provided for @workConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Confirm the actual amount earned by the worker.'**
  String get workConfirmHint;

  /// No description provided for @workConfirmLater.
  ///
  /// In en, this message translates to:
  /// **'Earned wages can be confirmed after the worker is assigned.'**
  String get workConfirmLater;

  /// No description provided for @workMinWage.
  ///
  /// In en, this message translates to:
  /// **'Wages cannot be below {amount} already paid'**
  String workMinWage(String amount);

  /// No description provided for @workUseAgreed.
  ///
  /// In en, this message translates to:
  /// **'Use agreed wage'**
  String get workUseAgreed;

  /// No description provided for @workNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get workNotes;

  /// No description provided for @workInstructions.
  ///
  /// In en, this message translates to:
  /// **'Work details or instructions'**
  String get workInstructions;

  /// No description provided for @workRole.
  ///
  /// In en, this message translates to:
  /// **'Work role'**
  String get workRole;

  /// No description provided for @workNewAssignment.
  ///
  /// In en, this message translates to:
  /// **'New event assignment'**
  String get workNewAssignment;

  /// No description provided for @workExistingAssignment.
  ///
  /// In en, this message translates to:
  /// **'Existing event worker'**
  String get workExistingAssignment;

  /// No description provided for @workPaymentCount.
  ///
  /// In en, this message translates to:
  /// **'Payments recorded {count}'**
  String workPaymentCount(int count);

  /// No description provided for @workNoPayments.
  ///
  /// In en, this message translates to:
  /// **'No payments recorded'**
  String get workNoPayments;

  /// No description provided for @workTxDetails.
  ///
  /// In en, this message translates to:
  /// **'Transaction details'**
  String get workTxDetails;

  /// No description provided for @workTxList.
  ///
  /// In en, this message translates to:
  /// **'Payment transactions'**
  String get workTxList;

  /// No description provided for @workBalance.
  ///
  /// In en, this message translates to:
  /// **'Pending wages'**
  String get workBalance;

  /// No description provided for @workSpent.
  ///
  /// In en, this message translates to:
  /// **'Paid to workers'**
  String get workSpent;

  /// No description provided for @workLifetimeEarned.
  ///
  /// In en, this message translates to:
  /// **'Lifetime earnings'**
  String get workLifetimeEarned;

  /// No description provided for @workByWorker.
  ///
  /// In en, this message translates to:
  /// **'Earnings by worker'**
  String get workByWorker;

  /// No description provided for @workMore.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get workMore;

  /// No description provided for @workReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get workReports;

  /// No description provided for @workEstimate.
  ///
  /// In en, this message translates to:
  /// **'Estimated wage'**
  String get workEstimate;

  /// No description provided for @workWage.
  ///
  /// In en, this message translates to:
  /// **'Worker wage'**
  String get workWage;

  /// No description provided for @workCostNote.
  ///
  /// In en, this message translates to:
  /// **'Expenses include estimated wages until you confirm them in Workers.'**
  String get workCostNote;

  /// No description provided for @workAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get workAddress;

  /// No description provided for @workRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from event'**
  String get workRemove;

  /// No description provided for @workRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this assignment and its wage from the event, earnings and expenses? The worker profile will stay.'**
  String get workRemoveConfirm;

  /// No description provided for @workRemoved.
  ///
  /// In en, this message translates to:
  /// **'Worker removed from this event'**
  String get workRemoved;

  /// No description provided for @workLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest assignment'**
  String get workLatest;

  /// No description provided for @workCost.
  ///
  /// In en, this message translates to:
  /// **'Wage cost incl. estimates'**
  String get workCost;

  /// No description provided for @dashYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get dashYesterday;

  /// No description provided for @dashFY.
  ///
  /// In en, this message translates to:
  /// **'Financial year'**
  String get dashFY;

  /// No description provided for @dashNextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get dashNextMonth;

  /// No description provided for @dashNext7.
  ///
  /// In en, this message translates to:
  /// **'Next 7 days'**
  String get dashNext7;

  /// No description provided for @dashNext15.
  ///
  /// In en, this message translates to:
  /// **'Next 15 days'**
  String get dashNext15;

  /// No description provided for @dashNext30.
  ///
  /// In en, this message translates to:
  /// **'Next 30 days'**
  String get dashNext30;

  /// No description provided for @dashEventBasis.
  ///
  /// In en, this message translates to:
  /// **'By event date'**
  String get dashEventBasis;

  /// No description provided for @dashTransactionBasis.
  ///
  /// In en, this message translates to:
  /// **'By transaction date'**
  String get dashTransactionBasis;

  /// No description provided for @dashActivity.
  ///
  /// In en, this message translates to:
  /// **'Financial activity'**
  String get dashActivity;

  /// No description provided for @dashActivityNote.
  ///
  /// In en, this message translates to:
  /// **'Income by entry date, manual expenses by expense date and wages by payment date.'**
  String get dashActivityNote;

  /// No description provided for @dashActivityCosts.
  ///
  /// In en, this message translates to:
  /// **'Expenses and wages paid'**
  String get dashActivityCosts;

  /// No description provided for @dashDifference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get dashDifference;

  /// No description provided for @dashEventProfit.
  ///
  /// In en, this message translates to:
  /// **'Event profit'**
  String get dashEventProfit;

  /// No description provided for @dashRecorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded income'**
  String get dashRecorded;

  /// No description provided for @dashCosts.
  ///
  /// In en, this message translates to:
  /// **'Event expenses'**
  String get dashCosts;

  /// No description provided for @dashMargin.
  ///
  /// In en, this message translates to:
  /// **'Profit margin'**
  String get dashMargin;

  /// No description provided for @dashPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get dashPrevious;

  /// No description provided for @dashCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get dashCurrent;

  /// No description provided for @dashDelta.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get dashDelta;

  /// No description provided for @dashAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Financial analytics'**
  String get dashAnalytics;

  /// No description provided for @dashTrends.
  ///
  /// In en, this message translates to:
  /// **'Historical trends'**
  String get dashTrends;

  /// No description provided for @dashDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get dashDetails;

  /// No description provided for @dashHide.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get dashHide;

  /// No description provided for @dashComparison.
  ///
  /// In en, this message translates to:
  /// **'Performance comparison'**
  String get dashComparison;

  /// No description provided for @dashWow.
  ///
  /// In en, this message translates to:
  /// **'Week over week'**
  String get dashWow;

  /// No description provided for @dashMom.
  ///
  /// In en, this message translates to:
  /// **'Month over month'**
  String get dashMom;

  /// No description provided for @dashYoy.
  ///
  /// In en, this message translates to:
  /// **'Year over year'**
  String get dashYoy;

  /// No description provided for @dashBaseNote.
  ///
  /// In en, this message translates to:
  /// **'Percentage change is unavailable when the previous value is zero or negative.'**
  String get dashBaseNote;

  /// No description provided for @dashNewEvent.
  ///
  /// In en, this message translates to:
  /// **'New Event'**
  String get dashNewEvent;

  /// No description provided for @dashPayWorker.
  ///
  /// In en, this message translates to:
  /// **'Pay Worker'**
  String get dashPayWorker;

  /// No description provided for @dashSelect.
  ///
  /// In en, this message translates to:
  /// **'Choose an event'**
  String get dashSelect;

  /// No description provided for @dashSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by event or venue'**
  String get dashSearch;

  /// No description provided for @dashActions.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get dashActions;

  /// No description provided for @dashToday.
  ///
  /// In en, this message translates to:
  /// **'Today’s operations'**
  String get dashToday;

  /// No description provided for @dashSchedule.
  ///
  /// In en, this message translates to:
  /// **'Today’s schedule'**
  String get dashSchedule;

  /// No description provided for @dashRegular.
  ///
  /// In en, this message translates to:
  /// **'Regular assignments'**
  String get dashRegular;

  /// No description provided for @dashServing.
  ///
  /// In en, this message translates to:
  /// **'Serving staff assignments'**
  String get dashServing;

  /// No description provided for @dashUnique.
  ///
  /// In en, this message translates to:
  /// **'Regular workers assigned'**
  String get dashUnique;

  /// No description provided for @dashAssigned.
  ///
  /// In en, this message translates to:
  /// **'With staff'**
  String get dashAssigned;

  /// No description provided for @dashUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Without staff'**
  String get dashUnassigned;

  /// No description provided for @dashRepeat.
  ///
  /// In en, this message translates to:
  /// **'Regular workers on multiple events today'**
  String get dashRepeat;

  /// No description provided for @dashWorkforce.
  ///
  /// In en, this message translates to:
  /// **'Workforce overview'**
  String get dashWorkforce;

  /// No description provided for @dashOpenWorkers.
  ///
  /// In en, this message translates to:
  /// **'Manage workforce'**
  String get dashOpenWorkers;

  /// No description provided for @dashActive.
  ///
  /// In en, this message translates to:
  /// **'Active registered workers'**
  String get dashActive;

  /// No description provided for @dashRegularWages.
  ///
  /// In en, this message translates to:
  /// **'Regular worker wages'**
  String get dashRegularWages;

  /// No description provided for @dashServingWages.
  ///
  /// In en, this message translates to:
  /// **'Serving staff wages'**
  String get dashServingWages;

  /// No description provided for @dashCost.
  ///
  /// In en, this message translates to:
  /// **'Combined labour cost'**
  String get dashCost;

  /// No description provided for @dashConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed wages'**
  String get dashConfirmed;

  /// No description provided for @dashEstimated.
  ///
  /// In en, this message translates to:
  /// **'Estimated wages'**
  String get dashEstimated;

  /// No description provided for @dashSettled.
  ///
  /// In en, this message translates to:
  /// **'Confirmed wages settled'**
  String get dashSettled;

  /// No description provided for @dashOpenCalendar.
  ///
  /// In en, this message translates to:
  /// **'Open calendar'**
  String get dashOpenCalendar;

  /// No description provided for @dashCalendar.
  ///
  /// In en, this message translates to:
  /// **'Event calendar'**
  String get dashCalendar;

  /// No description provided for @dashList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get dashList;

  /// No description provided for @dashMonth.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get dashMonth;

  /// No description provided for @dashStaff.
  ///
  /// In en, this message translates to:
  /// **'Staffing'**
  String get dashStaff;

  /// No description provided for @dashAnyStaff.
  ///
  /// In en, this message translates to:
  /// **'All staffing levels'**
  String get dashAnyStaff;

  /// No description provided for @dashAnyStatus.
  ///
  /// In en, this message translates to:
  /// **'All statuses'**
  String get dashAnyStatus;

  /// No description provided for @dashOnlyFuture.
  ///
  /// In en, this message translates to:
  /// **'Exclude past and completed events'**
  String get dashOnlyFuture;

  /// No description provided for @dashAllEvents.
  ///
  /// In en, this message translates to:
  /// **'See all events'**
  String get dashAllEvents;

  /// No description provided for @dashMaxDays.
  ///
  /// In en, this message translates to:
  /// **'Select up to 366 days.'**
  String get dashMaxDays;

  /// No description provided for @dashRefreshing.
  ///
  /// In en, this message translates to:
  /// **'Refreshing saved figures…'**
  String get dashRefreshing;

  /// No description provided for @servingStaff.
  ///
  /// In en, this message translates to:
  /// **'Serving staff'**
  String get servingStaff;

  /// No description provided for @servingWage.
  ///
  /// In en, this message translates to:
  /// **'Serving staff wage'**
  String get servingWage;

  /// No description provided for @servingEstimate.
  ///
  /// In en, this message translates to:
  /// **'Estimated serving staff wages'**
  String get servingEstimate;

  /// No description provided for @paymentPayer.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get paymentPayer;

  /// No description provided for @personalMe.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get personalMe;

  /// No description provided for @personalDad.
  ///
  /// In en, this message translates to:
  /// **'Dad'**
  String get personalDad;

  /// No description provided for @servingBusiness.
  ///
  /// In en, this message translates to:
  /// **'Business funds'**
  String get servingBusiness;

  /// No description provided for @servingSelect.
  ///
  /// In en, this message translates to:
  /// **'Select who paid'**
  String get servingSelect;

  /// No description provided for @servingRate.
  ///
  /// In en, this message translates to:
  /// **'Wage per person'**
  String get servingRate;

  /// No description provided for @servingAverage.
  ///
  /// In en, this message translates to:
  /// **'Average wage per assignment'**
  String get servingAverage;

  /// No description provided for @servingCount.
  ///
  /// In en, this message translates to:
  /// **'Staff count'**
  String get servingCount;

  /// No description provided for @servingRange.
  ///
  /// In en, this message translates to:
  /// **'Enter 1 to 1,00,000'**
  String get servingRange;

  /// No description provided for @servingAdd.
  ///
  /// In en, this message translates to:
  /// **'Add serving staff'**
  String get servingAdd;

  /// No description provided for @servingEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit group'**
  String get servingEdit;

  /// No description provided for @servingLock.
  ///
  /// In en, this message translates to:
  /// **'Confirm these wages earned by the group? The count and rate will be locked.'**
  String get servingLock;

  /// No description provided for @servingChanged.
  ///
  /// In en, this message translates to:
  /// **'The group changed. Refresh and check the latest details.'**
  String get servingChanged;

  /// No description provided for @servingCombined.
  ///
  /// In en, this message translates to:
  /// **'Combined workforce'**
  String get servingCombined;

  /// No description provided for @servingRegular.
  ///
  /// In en, this message translates to:
  /// **'Regular workers'**
  String get servingRegular;

  /// No description provided for @servingAllocated.
  ///
  /// In en, this message translates to:
  /// **'Paid against these wages'**
  String get servingAllocated;

  /// No description provided for @servingScope.
  ///
  /// In en, this message translates to:
  /// **'Totals use event dates and include estimates. Headcounts count each assignment, including repeat work.'**
  String get servingScope;

  /// No description provided for @servingRank.
  ///
  /// In en, this message translates to:
  /// **'Rank events by'**
  String get servingRank;

  /// No description provided for @servingExpense.
  ///
  /// In en, this message translates to:
  /// **'Total wages'**
  String get servingExpense;

  /// No description provided for @servingTrend.
  ///
  /// In en, this message translates to:
  /// **'Wage trends'**
  String get servingTrend;

  /// No description provided for @servingOutstanding.
  ///
  /// In en, this message translates to:
  /// **'Confirmed wages due'**
  String get servingOutstanding;

  /// No description provided for @servingCategory.
  ///
  /// In en, this message translates to:
  /// **'Workforce category'**
  String get servingCategory;

  /// No description provided for @ownerSettlements.
  ///
  /// In en, this message translates to:
  /// **'Owner settlements'**
  String get ownerSettlements;

  /// No description provided for @ownerContributions.
  ///
  /// In en, this message translates to:
  /// **'Personal contributions'**
  String get ownerContributions;

  /// No description provided for @ownerStatementUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Personal contributions are unavailable. Expense records remain visible. Retry before identifying payers or deleting expenses.'**
  String get ownerStatementUnavailable;

  /// No description provided for @ownerCombined.
  ///
  /// In en, this message translates to:
  /// **'Both owners'**
  String get ownerCombined;

  /// No description provided for @ownerManual.
  ///
  /// In en, this message translates to:
  /// **'Manual expenses'**
  String get ownerManual;

  /// No description provided for @ownerFunded.
  ///
  /// In en, this message translates to:
  /// **'Personally funded wage payments'**
  String get ownerFunded;

  /// No description provided for @ownerUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unclassified expenses'**
  String get ownerUnknown;

  /// No description provided for @ownerClassify.
  ///
  /// In en, this message translates to:
  /// **'Identify payer'**
  String get ownerClassify;

  /// No description provided for @ownerConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm payer. This cannot be changed later.'**
  String get ownerConfirm;

  /// No description provided for @ownerDate.
  ///
  /// In en, this message translates to:
  /// **'Expense date'**
  String get ownerDate;

  /// No description provided for @ownerOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening outstanding'**
  String get ownerOpening;

  /// No description provided for @ownerSpent.
  ///
  /// In en, this message translates to:
  /// **'Personal expenditure'**
  String get ownerSpent;

  /// No description provided for @ownerReceived.
  ///
  /// In en, this message translates to:
  /// **'Reimbursed (net)'**
  String get ownerReceived;

  /// No description provided for @ownerClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing outstanding'**
  String get ownerClosing;

  /// No description provided for @ownerCurrent.
  ///
  /// In en, this message translates to:
  /// **'Currently outstanding · all time'**
  String get ownerCurrent;

  /// No description provided for @ownerPending.
  ///
  /// In en, this message translates to:
  /// **'Pending reimbursement'**
  String get ownerPending;

  /// No description provided for @ownerPaid.
  ///
  /// In en, this message translates to:
  /// **'Reimbursed'**
  String get ownerPaid;

  /// No description provided for @ownerBalance.
  ///
  /// In en, this message translates to:
  /// **'Remaining'**
  String get ownerBalance;

  /// No description provided for @ownerFY.
  ///
  /// In en, this message translates to:
  /// **'Financial year'**
  String get ownerFY;

  /// No description provided for @ownerActivity.
  ///
  /// In en, this message translates to:
  /// **'Statement'**
  String get ownerActivity;

  /// No description provided for @ownerHistory.
  ///
  /// In en, this message translates to:
  /// **'Reimbursement history'**
  String get ownerHistory;

  /// No description provided for @ownerRecord.
  ///
  /// In en, this message translates to:
  /// **'Record reimbursement'**
  String get ownerRecord;

  /// No description provided for @ownerCarry.
  ///
  /// In en, this message translates to:
  /// **'Unsettled claims through the end date, including earlier balances. Oldest claims are paid first.'**
  String get ownerCarry;

  /// No description provided for @ownerSelect.
  ///
  /// In en, this message translates to:
  /// **'Select claims'**
  String get ownerSelect;

  /// No description provided for @ownerAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get ownerAll;

  /// No description provided for @ownerClear.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get ownerClear;

  /// No description provided for @ownerReversal.
  ///
  /// In en, this message translates to:
  /// **'Reversal'**
  String get ownerReversal;

  /// No description provided for @ownerReverse.
  ///
  /// In en, this message translates to:
  /// **'Reverse full settlement'**
  String get ownerReverse;

  /// No description provided for @ownerReason.
  ///
  /// In en, this message translates to:
  /// **'Reason for correction'**
  String get ownerReason;

  /// No description provided for @ownerReverseHint.
  ///
  /// In en, this message translates to:
  /// **'This reverses every allocation of this payment. The original stays in the statement.'**
  String get ownerReverseHint;

  /// No description provided for @ownerReversed.
  ///
  /// In en, this message translates to:
  /// **'Reversed'**
  String get ownerReversed;

  /// No description provided for @ownerExport.
  ///
  /// In en, this message translates to:
  /// **'Share statement'**
  String get ownerExport;

  /// No description provided for @ownerDateEstimate.
  ///
  /// In en, this message translates to:
  /// **'Using entry date'**
  String get ownerDateEstimate;

  /// No description provided for @ownerConflict.
  ///
  /// In en, this message translates to:
  /// **'The balance changed or the date is too early. Refresh and review the statement.'**
  String get ownerConflict;

  /// No description provided for @ownerPageLimit.
  ///
  /// In en, this message translates to:
  /// **'Select up to 1,000 claims at a time.'**
  String get ownerPageLimit;

  /// No description provided for @ownerSelectPayer.
  ///
  /// In en, this message translates to:
  /// **'Select who paid'**
  String get ownerSelectPayer;

  /// No description provided for @ownerClassifiedBy.
  ///
  /// In en, this message translates to:
  /// **'Classified by user'**
  String get ownerClassifiedBy;

  /// No description provided for @ownerNoTransfer.
  ///
  /// In en, this message translates to:
  /// **'Record only reimbursements already made. This does not transfer funds.'**
  String get ownerNoTransfer;

  /// No description provided for @ownerFullAmount.
  ///
  /// In en, this message translates to:
  /// **'Total reimbursement'**
  String get ownerFullAmount;

  /// No description provided for @ownerClaim.
  ///
  /// In en, this message translates to:
  /// **'Claim'**
  String get ownerClaim;

  /// No description provided for @ownerReference.
  ///
  /// In en, this message translates to:
  /// **'Reference / reason'**
  String get ownerReference;

  /// No description provided for @ownerReview.
  ///
  /// In en, this message translates to:
  /// **'Check the payer, amount, method and date before saving.'**
  String get ownerReview;

  /// No description provided for @dashRepeatFilter.
  ///
  /// In en, this message translates to:
  /// **'Same-day repeat assignments'**
  String get dashRepeatFilter;

  /// No description provided for @servingLockedWorker.
  ///
  /// In en, this message translates to:
  /// **'A confirmed or paid assignment cannot be removed or returned to an estimate.'**
  String get servingLockedWorker;

  /// No description provided for @incomeRetryNotice.
  ///
  /// In en, this message translates to:
  /// **'The result is unconfirmed. Retry without changing the details. If you leave, check recorded income before entering this payment again.'**
  String get incomeRetryNotice;

  /// No description provided for @financeRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Review unfinished financial record'**
  String get financeRecoveryTitle;

  /// No description provided for @financeRecoveryHint.
  ///
  /// In en, this message translates to:
  /// **'A financial record may already be saved. Open Finance to review and retry only the original record. Do not enter it again. If retry keeps failing, verify the records with the administrator.'**
  String get financeRecoveryHint;

  /// No description provided for @financeRecoverySuccess.
  ///
  /// In en, this message translates to:
  /// **'Original financial record confirmed.'**
  String get financeRecoverySuccess;

  /// No description provided for @eventEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit Event'**
  String get eventEdit;

  /// No description provided for @eventSave.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get eventSave;

  /// No description provided for @eventView.
  ///
  /// In en, this message translates to:
  /// **'View Event'**
  String get eventView;

  /// No description provided for @eventReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen Event'**
  String get eventReopen;

  /// No description provided for @eventMoveBack.
  ///
  /// In en, this message translates to:
  /// **'Move Back to Upcoming'**
  String get eventMoveBack;

  /// No description provided for @eventManage.
  ///
  /// In en, this message translates to:
  /// **'Manage {name}'**
  String eventManage(Object name);

  /// No description provided for @eventConfirm.
  ///
  /// In en, this message translates to:
  /// **'{action}?'**
  String eventConfirm(Object action);

  /// No description provided for @eventTransition.
  ///
  /// In en, this message translates to:
  /// **'“{name}” will move to {status}. Financial records, worker assignments and payments will be preserved.'**
  String eventTransition(Object name, Object status);

  /// No description provided for @eventDeleteWarning.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete “{name}” on {date}? This cannot be undone.'**
  String eventDeleteWarning(Object date, Object name);

  /// No description provided for @eventProtected.
  ///
  /// In en, this message translates to:
  /// **'This event cannot be deleted because it contains financial records or worker history.'**
  String get eventProtected;

  /// No description provided for @eventConflict.
  ///
  /// In en, this message translates to:
  /// **'The event has changed. Refresh and review it before trying again.'**
  String get eventConflict;

  /// No description provided for @eventSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes saved.'**
  String get eventSaved;

  /// No description provided for @eventCreated.
  ///
  /// In en, this message translates to:
  /// **'Event created.'**
  String get eventCreated;

  /// No description provided for @eventDeleted.
  ///
  /// In en, this message translates to:
  /// **'Event deleted.'**
  String get eventDeleted;

  /// No description provided for @eventDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved changes?'**
  String get eventDiscard;

  /// No description provided for @eventDiscardAction.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get eventDiscardAction;

  /// No description provided for @eventKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get eventKeep;

  /// No description provided for @eventInvalidText.
  ///
  /// In en, this message translates to:
  /// **'Use 1–255 valid characters.'**
  String get eventInvalidText;

  /// No description provided for @eventSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by title, venue or ID'**
  String get eventSearch;

  /// No description provided for @eventAllDates.
  ///
  /// In en, this message translates to:
  /// **'All dates'**
  String get eventAllDates;

  /// No description provided for @eventSort.
  ///
  /// In en, this message translates to:
  /// **'Sort events'**
  String get eventSort;

  /// No description provided for @eventRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get eventRecommended;

  /// No description provided for @eventNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest date first'**
  String get eventNewest;

  /// No description provided for @eventOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest date first'**
  String get eventOldest;

  /// No description provided for @eventRecent.
  ///
  /// In en, this message translates to:
  /// **'Recently created'**
  String get eventRecent;

  /// No description provided for @eventLargest.
  ///
  /// In en, this message translates to:
  /// **'Most guests first'**
  String get eventLargest;

  /// No description provided for @eventNameSort.
  ///
  /// In en, this message translates to:
  /// **'Name A–Z'**
  String get eventNameSort;

  /// No description provided for @eventResults.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total}'**
  String eventResults(Object shown, Object total);

  /// No description provided for @eventReset.
  ///
  /// In en, this message translates to:
  /// **'Reset filters'**
  String get eventReset;

  /// No description provided for @eventNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No events match these filters.'**
  String get eventNoMatches;

  /// No description provided for @eventOverdue.
  ///
  /// In en, this message translates to:
  /// **'Past date · still upcoming'**
  String get eventOverdue;

  /// No description provided for @eventRunningGroup.
  ///
  /// In en, this message translates to:
  /// **'Running now'**
  String get eventRunningGroup;

  /// No description provided for @eventCompletedGroup.
  ///
  /// In en, this message translates to:
  /// **'Completed events'**
  String get eventCompletedGroup;

  /// No description provided for @eventGuests.
  ///
  /// In en, this message translates to:
  /// **'{count} guests'**
  String eventGuests(Object count);

  /// No description provided for @eventAssigned.
  ///
  /// In en, this message translates to:
  /// **'Assigned workers'**
  String get eventAssigned;

  /// No description provided for @eventProfit.
  ///
  /// In en, this message translates to:
  /// **'Recorded profit'**
  String get eventProfit;

  /// No description provided for @eventUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get eventUnavailable;

  /// No description provided for @eventClear.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get eventClear;

  /// No description provided for @eventStale.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t refresh. Showing the last available details.'**
  String get eventStale;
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
      <String>['en', 'te'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'te':
      return AppLocalizationsTe();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'D-AI-LY';

  @override
  String get navHome => 'Home';

  @override
  String get navGoals => 'Goals';

  @override
  String get navCalendar => 'Calendar';

  @override
  String get navExpenses => 'Money';

  @override
  String get onbSkip => 'Skip';

  @override
  String get onbNext => 'Next';

  @override
  String get onbStart => 'Get started';

  @override
  String get onbTitle1 => 'One sentence is enough';

  @override
  String get onbBody1 =>
      'Manage schedules, money, and goals with a single line of natural language.';

  @override
  String get onbTitle2 => 'Your coach breaks goals down';

  @override
  String get onbBody2 => 'Goals become weekly tasks with progress tracking.';

  @override
  String get onbTitle3 => 'A gentle nudge when you slip';

  @override
  String get onbBody3 => 'We detect inactivity and help you restart softly.';

  @override
  String get onbTitle4 => 'Your data stays on your device';

  @override
  String get onbBody4 => 'Personal data is stored locally and PII is masked.';

  @override
  String get setTitle => 'Settings';

  @override
  String get setTheme => 'Theme';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeAuto => 'Auto (time)';

  @override
  String get setReplayOnboarding => 'Replay onboarding';

  @override
  String get setReplayOnboardingSub => 'Show the intro screens on next launch.';

  @override
  String get setReplayOnboardingDone => 'Onboarding will show on next launch.';

  @override
  String get setExport => 'Export data';

  @override
  String get setExportSub => 'Save all data to a backup file';

  @override
  String setExportDone(String path) {
    return 'Backup saved: $path';
  }

  @override
  String get setImport => 'Import data';

  @override
  String get setImportSub => 'Restore from backup (replaces current data)';

  @override
  String get setImportConfirmTitle => 'Import data';

  @override
  String get setImportConfirmBody =>
      'This will replace current data with the backup. Continue?';

  @override
  String get setImportDone => 'Restored. Please restart the app.';

  @override
  String get setImportMissing => 'No backup file found.';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonRestore => 'Restore';

  @override
  String get setBackend => 'Backend URL';

  @override
  String get setVersion => 'Version';

  @override
  String get greetDawn => 'Quiet early hours';

  @override
  String get greetMorning => 'Good morning';

  @override
  String get greetAfternoon => 'Good afternoon';

  @override
  String get greetEvening => 'Good evening';

  @override
  String chipTodayEvents(int n) {
    return 'Today $n';
  }

  @override
  String chipActiveGoals(int n) {
    return 'Goals $n';
  }

  @override
  String chipOverdue(int n) {
    return 'Overdue $n';
  }

  @override
  String get homeGoalsSection => 'Goals in progress';

  @override
  String get homeEmpty =>
      'Type a schedule, expense, or goal in the input bar below.';

  @override
  String get inputHint => 'Type anything in natural language';

  @override
  String get moodDialogTitle => 'How do you feel today?';

  @override
  String get moodTrend => 'View trend';
}

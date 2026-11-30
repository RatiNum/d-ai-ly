// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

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
  String get onbBody3 =>
      'If you put a goal off for a while, the coach notices and helps you restart gently.';

  @override
  String get onbTitle4 => 'Your data stays on your device';

  @override
  String get onbBody4 =>
      'Records stay on this device, and personal info like names and phone numbers is masked before the AI reads it.';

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
  String get setPalette => 'Color theme';

  @override
  String get paletteClassic => 'Classic';

  @override
  String get paletteCoral => 'Coral & Mocha';

  @override
  String get setReplayOnboarding => 'Replay onboarding';

  @override
  String get setReplayOnboardingSub => 'Show the intro screens on next launch.';

  @override
  String get setReplayOnboardingDone => 'Onboarding will show on next launch.';

  @override
  String get setAlarms => 'Alarms';

  @override
  String get setAlarmsSub => 'See, change, or turn off your alarms';

  @override
  String get setMorningBrief => 'Morning brief';

  @override
  String get setMorningBriefSub =>
      'One line each morning with today\'s events, tasks and budget';

  @override
  String get setEveningPrompt => 'Evening one-liner';

  @override
  String get setEveningPromptSub =>
      'Asks in the evening what you spent or did · reply right from the notification';

  @override
  String get setBriefTime => 'Time';

  @override
  String get setPaymentCapture => 'Record from payment alerts';

  @override
  String get setPaymentCaptureSub =>
      'Reads the amount and merchant from card and pay app alerts and adds them to the ledger · alert text is never stored or sent off the device';

  @override
  String get setPaymentCaptureOn => 'Reading payment alerts into the ledger';

  @override
  String get setPaymentCaptureNeedsAccess =>
      'Allow notification access to start recording';

  @override
  String get setPaymentCaptureAllow => 'Allow notification access';

  @override
  String get setPaymentCaptureAllowSub =>
      'Turn on D-AI-LY in system settings and come back';

  @override
  String get setDeviceCal => 'Device calendar';

  @override
  String get setDeviceCalShow => 'Show device calendar events';

  @override
  String get setDeviceCalShowSub =>
      'Shows events from your phone\'s calendars alongside yours · read-only, nothing is saved in the app';

  @override
  String get setDeviceCalNone => 'No calendars on this device';

  @override
  String get setDeviceCalMirror =>
      'Also write D-AI-LY events to a device calendar';

  @override
  String get setDeviceCalMirrorSub =>
      'Events you save after turning this on are copied there · existing events aren\'t copied';

  @override
  String get setDeviceCalTarget => 'Calendar to write to';

  @override
  String get setDeviceCalTargetNote =>
      'If you pick an account calendar such as Google or iCloud, these events also sync to that account';

  @override
  String get setDeviceCalNoWritable => 'No writable calendars on this device';

  @override
  String get setDeviceCalDenied =>
      'Calendar access isn\'t allowed, so device calendars can\'t be used. Try again, or allow calendar access for D-AI-LY in system settings.';

  @override
  String get setDeviceCalRetry => 'Try again';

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
  String get setImportDone => 'Restored.';

  @override
  String get setImportMissing => 'No backup file found.';

  @override
  String get setExportSubEncrypted =>
      'Save all data to a backup file · Encrypted';

  @override
  String get backupPassTitle => 'Backup password';

  @override
  String get backupPassOn => 'Set · exports are encrypted';

  @override
  String get backupPassOff => 'Not set · exports are not encrypted';

  @override
  String get backupPassSetTitle => 'Set backup password';

  @override
  String get backupPassNew => 'New password';

  @override
  String get backupPassConfirmField => 'Confirm password';

  @override
  String get backupPassTooShort => 'Use at least 4 characters.';

  @override
  String get backupPassMismatch => 'Passwords don\'t match.';

  @override
  String get backupPassEnterTitle => 'Enter backup password';

  @override
  String get backupPassField => 'Password';

  @override
  String get backupPassWrong => 'Incorrect password.';

  @override
  String get backupPassChange => 'Change';

  @override
  String get backupPassClear => 'Remove';

  @override
  String get backupPassClearConfirm =>
      'Remove the backup password? Future exports won\'t be encrypted.';

  @override
  String get backupPassSaved => 'Backup password set.';

  @override
  String get backupPassCleared => 'Backup password removed.';

  @override
  String get backupAutoTitle => 'Auto backup';

  @override
  String get backupAutoSub =>
      'Daily automatic backup · kept on device (last 7) · not encrypted, even with a password';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get setDiagnostics => 'Diagnostic log';

  @override
  String get setDiagnosticsSub =>
      'Errors recorded on this device (never sent automatically)';

  @override
  String get setDiagnosticsShare => 'Export';

  @override
  String get setDiagnosticsClear => 'Clear';

  @override
  String get setDiagnosticsEmpty =>
      'No errors recorded.\nAnything that goes wrong shows up here.';

  @override
  String get draftBadge => 'Draft';

  @override
  String get setDraftPreview => 'On-device draft preview';

  @override
  String get setDraftPreviewSub =>
      'Show an instant on-device reading while waiting · saving still uses the server result';

  @override
  String get setInputSuggestions => 'Recent input suggestions';

  @override
  String get setInputSuggestionsSub =>
      'Show frequent inputs as chips when you tap the input bar · computed only from on-device history';

  @override
  String get setClipboardSuggest => 'Suggest copied text';

  @override
  String get setClipboardSuggestSub =>
      'When you come back to the app or tap the input bar, offers to add a copied schedule or expense sentence · copied text is never stored';

  @override
  String get learnInputSuggestionsDesc =>
      'Collects sentences you saved from the input bar and shows the frequent ones again as chips. Same switch as Recent input suggestions in Settings';

  @override
  String learnInputSuggestionsFact(String text, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '\'$text\' · used $count times',
      one: '\'$text\' · used once',
    );
    return '$_temp0';
  }

  @override
  String get a11ySend => 'Send';

  @override
  String get a11yPrevMonth => 'Previous month';

  @override
  String get a11yNextMonth => 'Next month';

  @override
  String get a11yPickMonth => 'Pick month';

  @override
  String get a11yDecreaseWeeks => 'One week shorter';

  @override
  String get a11yIncreaseWeeks => 'One week longer';

  @override
  String get a11yDeleteTask => 'Delete task';

  @override
  String get a11yDeleteSubGoal => 'Delete sub-goal';

  @override
  String get a11yDeleteModel => 'Delete offline model';

  @override
  String get acctSection => 'Account';

  @override
  String get acctSignedOut => 'Not signed in';

  @override
  String get acctGoogle => 'Sign in with Google';

  @override
  String get acctApple => 'Sign in with Apple';

  @override
  String get acctSignOut => 'Sign out';

  @override
  String get acctLinkedNote =>
      'This device stays linked to your account after sign-out (for server usage accounting). Deleting the account removes the link.';

  @override
  String get setInsightsSync => 'Sync interaction history to server';

  @override
  String get setInsightsSyncSub =>
      'Only records made after you turn this on, as mood, topic and function names. Your sentences, amounts and titles are never sent; turning it off deletes the server copy';

  @override
  String get acctDelete => 'Delete account';

  @override
  String get acctDeleteConfirm =>
      'Deletes your server-side account info (plan · links) and synced insights, and signs you out. Calendar and money data on this device are not affected. Continue?';

  @override
  String get acctDeleteDone => 'Account deleted.';

  @override
  String get acctSignInFail => 'Sign-in failed. Please try again.';

  @override
  String get acctWhySignIn =>
      'Everything works without an account. Signing in unlocks upcoming premium features and cross-device sync. Personal data stays on this device, as it does now.';

  @override
  String get setBackend => 'Backend URL';

  @override
  String get setDemoSeed => 'Demo data';

  @override
  String get setDemoSeedSub =>
      'Insert or clear one month of events, spending, goals and moods (for demos)';

  @override
  String get setDemoSeedSubSeeded => 'Demo data is loaded';

  @override
  String get setDemoSeedPrompt =>
      'Existing demo data is replaced. Records you entered yourself are kept.';

  @override
  String get setDemoSeedInsert => 'Insert';

  @override
  String get setDemoSeedClear => 'Clear';

  @override
  String setDemoSeedDone(int n) {
    return 'Inserted $n demo records';
  }

  @override
  String get setDemoSeedCleared => 'Demo data cleared';

  @override
  String get usabilityMode => 'Usability test';

  @override
  String get usabilityModeSub =>
      'For the exhibition booth. Measures taps and time per task; results stay on this device';

  @override
  String get usabilityResults => 'Test results';

  @override
  String get usabilityResultsSub =>
      'Per-participant attempts, averages by input method, CSV export';

  @override
  String get usabilityPanelOpen => 'Open test panel';

  @override
  String get usabilityPanelClose => 'Collapse test panel';

  @override
  String get usabilityParticipant => 'Participant';

  @override
  String get usabilityNextParticipant => 'Next participant';

  @override
  String get usabilityEnterParticipant => 'Enter ID';

  @override
  String get usabilityParticipantHint => 'e.g. P6';

  @override
  String get usabilityParticipantNeeded => 'Pick a participant first';

  @override
  String get usabilityTask => 'Task';

  @override
  String get usabilityStart => 'Start';

  @override
  String get usabilityStop => 'Stop';

  @override
  String get usabilitySkip => 'Skip';

  @override
  String usabilityLive(int taps, int seconds) {
    return '$taps taps · ${seconds}s';
  }

  @override
  String usabilityAttemptLine(String method, int taps, String seconds) {
    return '$method · $taps taps · ${seconds}s';
  }

  @override
  String get usabilityMethodSentence => 'Sentence';

  @override
  String get usabilityMethodVoice => 'Voice';

  @override
  String get usabilityMethodQuick => 'Quick entry';

  @override
  String get usabilityMethodTile => 'Frequent tile';

  @override
  String get usabilityMethodPhoto => 'Photo';

  @override
  String get usabilityMethodOther => 'Other';

  @override
  String get usabilityMethodNone => 'Not saved';

  @override
  String get usabilityEndSaved => 'Saved';

  @override
  String get usabilityEndStopped => 'Stopped';

  @override
  String get usabilityEndSkipped => 'Skipped';

  @override
  String get usabilityCorrected => 'Corrected';

  @override
  String usabilityWrongSaves(int n) {
    return 'Saved as another kind ${n}x';
  }

  @override
  String get usabilityByMethod =>
      'Averages by input method (successful attempts)';

  @override
  String usabilityStatLine(
    int n,
    String meanTaps,
    String medianTaps,
    String meanSeconds,
    String medianSeconds,
  ) {
    return '$n runs · taps mean $meanTaps (median $medianTaps) · mean ${meanSeconds}s (median ${medianSeconds}s)';
  }

  @override
  String get usabilityByParticipant => 'By participant';

  @override
  String get usabilityEmpty =>
      'No attempts yet.\nTurn on Usability test in Settings to show the test panel.';

  @override
  String get usabilityExport => 'Export CSV';

  @override
  String get usabilityCopy => 'Copy CSV';

  @override
  String get usabilityCopied => 'CSV copied to the clipboard';

  @override
  String get usabilityClear => 'Clear all';

  @override
  String get usabilityClearTitle => 'Clear all test results?';

  @override
  String get usabilityClearBody =>
      'The participant list and attempts are removed from this device. Export the CSV first to keep them.';

  @override
  String get usabilityCleared => 'Test results cleared';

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
  String chipStreak(int n) {
    return 'Streak ${n}d';
  }

  @override
  String get homeGoalsSection => 'Goals in progress';

  @override
  String get homeEmpty =>
      'Type a schedule, expense, or goal in the input bar below.';

  @override
  String get todayCardTitle => 'Today';

  @override
  String get todayAllDone => 'All done for today — nice work!';

  @override
  String nextTaskPrefix(String title) {
    return 'Next: $title';
  }

  @override
  String get overdueMoveToday => 'Move to today';

  @override
  String overdueMovedN(int n) {
    return 'Moved $n tasks to today';
  }

  @override
  String get xpSuffix => 'XP';

  @override
  String xpToNextLevel(int n) {
    return 'To next level: $n XP';
  }

  @override
  String get inputHint => 'e.g. Coffee 4500 won · Meeting at 3pm';

  @override
  String get inputHintGoals => 'e.g. Create a goal for TOEIC 900';

  @override
  String get inputHintCalendar => 'e.g. Fri 7pm dinner';

  @override
  String get inputHintExpenses => 'e.g. Lunch 9000 won';

  @override
  String get voiceStart => 'Voice input';

  @override
  String get voiceStop => 'Stop listening';

  @override
  String get voiceListening => 'Listening…';

  @override
  String get voiceUnavailable => 'The microphone isn\'t available';

  @override
  String get voiceNothingHeard => 'Didn\'t catch that. Please try again';

  @override
  String get clarifyDismiss => 'Close question';

  @override
  String get clarifyAnswerHint => 'Pick an answer or type it';

  @override
  String clarifyAm(int hour) {
    return '$hour AM';
  }

  @override
  String clarifyPm(int hour) {
    return '$hour PM';
  }

  @override
  String get clarifyToday => 'Today';

  @override
  String get clarifyTomorrow => 'Tomorrow';

  @override
  String get clarifyDayAfter => 'Day after tomorrow';

  @override
  String get clarifyPickDate => 'Pick a date';

  @override
  String get clarifyPickTime => 'Pick a time';

  @override
  String get suggestRecent => 'Recent inputs';

  @override
  String get suggestEdit => 'Edit before sending';

  @override
  String get suggestHide => 'Hide this suggestion';

  @override
  String get suggestAccept => 'Press Tab to fill in';

  @override
  String timePatternPrompt(String slot, String what, String amount) {
    return 'Around this time you usually log $slot $what $amount. Log it now?';
  }

  @override
  String timePatternChip(String slot, String what, String amount) {
    return '$what $amount ($slot)';
  }

  @override
  String get timePatternChipTooltip =>
      'You usually log this around now · tap to log it';

  @override
  String get timePatternRecord => 'Log';

  @override
  String get timePatternNotToday => 'Not today';

  @override
  String timePatternMuted(int days) {
    return 'This suggestion will rest for $days days';
  }

  @override
  String timePatternFact(String day, String time, String what, String amount) {
    return '$day around $time: $what $amount';
  }

  @override
  String get learnTimePatternsTitle => 'Time-of-day suggestions';

  @override
  String get learnTimePatternsDesc =>
      'Suggests expenses you usually log around this time, on Home and above the input bar';

  @override
  String get slotMorning => 'morning';

  @override
  String get slotLunch => 'lunch';

  @override
  String get slotAfternoon => 'afternoon';

  @override
  String get slotEvening => 'evening';

  @override
  String get slotNight => 'late-night';

  @override
  String get dayKindWeekday => 'Weekdays';

  @override
  String get dayKindWeekend => 'Weekends';

  @override
  String favoriteOffer(String label, String josa) {
    return 'Pin \'$label\' to your favorites?';
  }

  @override
  String get favoriteOfferPin => 'Pin';

  @override
  String get favoriteOfferNo => 'No thanks';

  @override
  String get favoriteChipTooltip => 'Favorite · tap to save it now';

  @override
  String get favoriteAdd => 'Add to favorites';

  @override
  String get favoriteRemove => 'Remove from favorites';

  @override
  String favoriteFact(String label, String josa) {
    return '\'$label\' is pinned to your favorites';
  }

  @override
  String get learnFavoritesTitle => 'Favorite suggestions';

  @override
  String get learnFavoritesDesc =>
      'When you save the same entry three times within 30 days, we ask once whether to pin it. Favorites show first, with a star, above the input bar, and stay when you reset';

  @override
  String get learnedTitle => 'What D-AI-LY has learned';

  @override
  String get learnedHeader =>
      'Learns only from records on this device and never sends them to a server.';

  @override
  String get learnedSectionInput => 'Input habits';

  @override
  String get learnedSectionMoney => 'Money';

  @override
  String get learnedSectionSchedule => 'Schedule';

  @override
  String get learnedEmpty =>
      'Nothing learned yet. It builds up here as you use the app.';

  @override
  String get learnedOffNote =>
      'Off. What it learned is kept and used again when you turn it back on.';

  @override
  String get learnedReset => 'Start learning over';

  @override
  String get learnedResetConfirmTitle => 'Start learning over?';

  @override
  String learnedResetConfirmBody(String title) {
    return 'Forgets what \'$title\' has learned so far and learns again from now on. Your records stay as they are.';
  }

  @override
  String get learnedResetAction => 'Start over';

  @override
  String learnedResetDone(String title) {
    return '\'$title\' started learning over';
  }

  @override
  String get learnedSettingsSub =>
      'See what the app learned from on-device records, turn it off or start over';

  @override
  String learnedSettingsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Learning $count things',
      one: 'Learning 1 thing',
    );
    return '$_temp0';
  }

  @override
  String get learnedSettingsAllOff => 'All turned off';

  @override
  String get learnedViewLink => 'What it learned';

  @override
  String clipboardOffer(String text) {
    return 'Copied: \'$text\'';
  }

  @override
  String get clipboardInsert => 'Add';

  @override
  String get clipboardDismiss => 'Dismiss';

  @override
  String shareOffer(String text) {
    return 'Shared: \'$text\'';
  }

  @override
  String get shareImageReceipt => 'Read as a receipt';

  @override
  String get shareImageSchedule => 'Read as a schedule photo';

  @override
  String get moodDialogTitle => 'How do you feel today?';

  @override
  String get moodLogButton => 'Log today\'s mood';

  @override
  String get moodTrend => 'View trend';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonSave => 'Save';

  @override
  String get commonClose => 'Close';

  @override
  String get typeHabit => 'Habit';

  @override
  String get typeSaving => 'Saving';

  @override
  String get typeProject => 'Project';

  @override
  String amountWon(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return '₩$nString';
  }

  @override
  String loadFailed(String e) {
    return 'Load failed: $e';
  }

  @override
  String get goalsTitle => 'Goals';

  @override
  String get goalsEmptyTitle => 'No goals yet';

  @override
  String get goalsEmptySub =>
      'Try the input bar below.\ne.g. \"Get a certificate in 3 months\"\n\"Save 3 million won by December\"';

  @override
  String get emptyCtaAddGoal => 'Create your first goal';

  @override
  String get goalQuickTitle => 'What\'s your goal?';

  @override
  String get goalQuickManual => 'Enter manually';

  @override
  String get goalKindExam => 'Exam & license';

  @override
  String get goalKindWorkout => 'Exercise habit';

  @override
  String get goalKindStudy => 'Study habit';

  @override
  String get goalKindReading => 'Reading';

  @override
  String get goalQuickBack => 'Back to goals';

  @override
  String get goalQuickTitleLabel => 'Goal name';

  @override
  String goalQuickPeriod(int weeks, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: '$weeks wks',
      one: '1 wk',
    );
    return '$_temp0 · by $date';
  }

  @override
  String get goalQuickPeriodLabel => 'Duration';

  @override
  String goalWeeks(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n wks',
      one: '1 wk',
    );
    return '$_temp0';
  }

  @override
  String get goalQuickScoreLabel => 'Target score';

  @override
  String goalScore(int n) {
    return '$n';
  }

  @override
  String get goalToeicName => 'TOEIC';

  @override
  String goalTitleScore(String name, int score) {
    return '$name $score';
  }

  @override
  String get goalQuickFreqLabel => 'How often';

  @override
  String get goalFreqDaily => 'daily';

  @override
  String goalFreqWeekly(int n) {
    return '${n}x a week';
  }

  @override
  String get goalQuickAmountLabel => 'Each time';

  @override
  String goalAmountPages(int n) {
    return '$n pages';
  }

  @override
  String goalAmountChapters(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String get goalActWorkout => 'Exercise';

  @override
  String get goalActStudy => 'Study';

  @override
  String get goalActReading => 'Read';

  @override
  String goalTitleHabit(String freq, String amount, String activity) {
    return '$activity $amount $freq';
  }

  @override
  String get goalTitleExam => 'Exam prep';

  @override
  String get goalTitleProject => 'Finish a project';

  @override
  String get goalQuickPurposeLabel => 'For';

  @override
  String get goalPurposeTrip => 'Travel';

  @override
  String get goalPurposeEmergency => 'Emergency';

  @override
  String get goalPurposeGadget => 'Gadgets';

  @override
  String get goalPurposeGift => 'Gifts';

  @override
  String get goalPurposeOther => 'Other';

  @override
  String get goalSavingTrip => 'Travel fund';

  @override
  String get goalSavingEmergency => 'Emergency fund';

  @override
  String get goalSavingGadget => 'Gadget fund';

  @override
  String get goalSavingGift => 'Gift fund';

  @override
  String goalTitleSaving(String purpose, String amount) {
    return '$purpose $amount';
  }

  @override
  String goalTitleSaveAmount(String amount) {
    return 'Save $amount';
  }

  @override
  String get goalQuickPickAmount => 'Other amount';

  @override
  String get goalQuickMakePlan => 'Make a plan';

  @override
  String get goalQuickPlanning => 'Making a plan…';

  @override
  String get goalQuickNeedAmount => 'Choose a target amount';

  @override
  String get goalQuickOffline =>
      'You\'re offline, so a plan can\'t be made. Try again once you\'re connected.';

  @override
  String get goalQuickWithoutPlan => 'Create without a plan';

  @override
  String goalQuickCreated(String title) {
    return 'Created goal \'$title\'';
  }

  @override
  String get goalCreateUndone => 'Undid creating the goal';

  @override
  String get tooltipSavingAlloc => 'Savings split';

  @override
  String get tooltipArchive => 'Archive';

  @override
  String get tooltipAddGoal => 'Add goal';

  @override
  String get tooltipNudge => 'Alerts';

  @override
  String get tooltipSearch => 'Search';

  @override
  String get tooltipSettings => 'Settings';

  @override
  String get editGoal => 'Edit goal';

  @override
  String get deadlineNone => 'No deadline';

  @override
  String get pickDeadline => 'Pick deadline';

  @override
  String get taskEmpty => 'No confirmed tasks yet.';

  @override
  String get abandon => 'Abandon';

  @override
  String get goalOpen => 'Open';

  @override
  String get goalAbandoned => 'Goal abandoned.';

  @override
  String get goalDeleteConfirmTitle => 'Delete goal';

  @override
  String goalDeleteConfirmBody(String title) {
    return 'Delete the goal \'$title\'?';
  }

  @override
  String goalDeleteConfirmTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Its $count tasks are deleted too.',
      one: 'Its task is deleted too.',
    );
    return '$_temp0';
  }

  @override
  String get goalDeleted => 'Goal deleted.';

  @override
  String get reschedule => 'Reschedule';

  @override
  String get savingDeposit => 'Deposit';

  @override
  String get savingDepositNotSplit =>
      'Nothing was split automatically. Tap a sub-goal to deposit into it directly.';

  @override
  String get savingDepositFull => 'This goal is already fully saved.';

  @override
  String get savingSubBtn => 'Sub';

  @override
  String get addSubGoal => 'Add sub-goal';

  @override
  String get subTitleHint => 'Title (e.g. Flights)';

  @override
  String get targetAmount => 'Target amount';

  @override
  String get ratioWeight => 'Ratio weight';

  @override
  String get amountLabel => 'Amount';

  @override
  String taskLoadError(String e) {
    return 'Couldn\'t load tasks: $e';
  }

  @override
  String recommendedTasks(int n) {
    return 'Suggested tasks ($n wks)';
  }

  @override
  String confirmCount(int n) {
    return 'Confirm $n';
  }

  @override
  String weekN(String n) {
    return 'Week $n';
  }

  @override
  String get rescheduleTitle => 'Reschedule goal';

  @override
  String get modeRedistribute => 'Redistribute';

  @override
  String get modeSprint => 'Sprint';

  @override
  String get modeExtend => 'Extend';

  @override
  String get extendPrefix => 'Extend: ';

  @override
  String weeksN(int n) {
    return '$n wks';
  }

  @override
  String proposalN(int n) {
    return 'Proposal ($n)';
  }

  @override
  String get previewBtn => 'Preview';

  @override
  String get applyBtn => 'Apply';

  @override
  String applyFailed(String e) {
    return 'Apply failed: $e';
  }

  @override
  String get rescheduleFailed => 'Couldn\'t get a proposal.';

  @override
  String get calTitle => 'Calendar';

  @override
  String get tooltipAddEvent => 'Add event';

  @override
  String get calDayEmpty => 'No events this day.';

  @override
  String get calJumpToday => 'Go to today';

  @override
  String get calTodayLabel => 'Today';

  @override
  String get calAddForDay => 'Add event on this day';

  @override
  String get editEvent => 'Edit event';

  @override
  String get titleLabel => 'Title';

  @override
  String get weekdaysNarrow => 'S,M,T,W,T,F,S';

  @override
  String get addEventTitle => 'Add event';

  @override
  String get titleRequired => 'Title (required)';

  @override
  String get repeatNone => 'None';

  @override
  String get repeatDaily => 'Daily';

  @override
  String get repeatWeekly => 'Weekly';

  @override
  String get repeatMonthly => 'Monthly';

  @override
  String get enterTitle => 'Please enter a title.';

  @override
  String get calAlarmToggle => 'Alarm';

  @override
  String get calClearTime => 'Clear time';

  @override
  String get eventEndTime => 'End time';

  @override
  String get eventEndBeforeStart => 'The end time must be after the start time';

  @override
  String eventUsualLength(String length) {
    return 'Usual $length';
  }

  @override
  String get quickEventTitle => 'What\'s the event?';

  @override
  String get quickEventTypeTitle => 'Type a title';

  @override
  String get quickEventTitleHint => 'Event title';

  @override
  String get quickEventNext => 'Next';

  @override
  String get quickEventBackToTitles => 'Back to titles';

  @override
  String get quickEventPickDate => 'Pick a date';

  @override
  String get quickEventAm => 'AM';

  @override
  String get quickEventPm => 'PM';

  @override
  String quickEventHourAm(int h) {
    return '$h AM';
  }

  @override
  String quickEventHourPm(int h) {
    return '$h PM';
  }

  @override
  String quickEventSaved(String title) {
    return 'Saved event \'$title\'';
  }

  @override
  String get quickEventUndone => 'Removed the event';

  @override
  String get eventTemplateMeeting => 'Meeting';

  @override
  String get eventTemplateAppointment => 'Appointment';

  @override
  String get eventTemplateMeal => 'Meal';

  @override
  String get eventTemplateWorkout => 'Workout';

  @override
  String get eventTemplateHospital => 'Doctor';

  @override
  String get eventTemplateLesson => 'Class';

  @override
  String get eventTemplateStudy => 'Study';

  @override
  String get eventTemplateBirthday => 'Birthday';

  @override
  String get eventTemplateTrip => 'Trip';

  @override
  String get eventTemplateBeauty => 'Salon';

  @override
  String get eventTemplateShopping => 'Shopping';

  @override
  String get eventTemplateOther => 'Other';

  @override
  String get quickAlarmTitle => 'What\'s the alarm for?';

  @override
  String get quickAlarmTypeLabel => 'Type a name';

  @override
  String get quickAlarmLabelHint => 'Alarm name';

  @override
  String get quickAlarmBackToLabels => 'Back to names';

  @override
  String quickAlarmInMinutes(int n) {
    return 'In $n min';
  }

  @override
  String get quickAlarmInOneHour => 'In 1 hour';

  @override
  String get quickAlarmPickTime => 'Pick a time';

  @override
  String get quickAlarmMinuteRow => 'Min';

  @override
  String quickAlarmMinute(int m) {
    return '$m min';
  }

  @override
  String get quickAlarmOnTheHour => 'On the hour';

  @override
  String get quickAlarmOnce => 'Once';

  @override
  String get quickAlarmWeekdays => 'Weekdays';

  @override
  String get quickAlarmWeekend => 'Weekends';

  @override
  String get quickAlarmPickDays => 'Pick days';

  @override
  String get quickAlarmNeedTime => 'Choose when it rings';

  @override
  String get quickAlarmNeedDays => 'Choose the days';

  @override
  String get quickAlarmSave => 'Set alarm';

  @override
  String get quickAlarmReplace => 'Change alarm';

  @override
  String quickAlarmSet(String when, String label) {
    return 'Alarm \'$label\' set for $when';
  }

  @override
  String get quickAlarmExists => 'That alarm is already set';

  @override
  String get quickAlarmRestoredOld => 'Restored the previous alarm';

  @override
  String get alarmTemplateWake => 'Wake up';

  @override
  String get alarmTemplateMedicine => 'Medicine';

  @override
  String get alarmTemplateLeave => 'Leave';

  @override
  String get alarmTemplateWater => 'Drink water';

  @override
  String get alarmTemplateWorkout => 'Workout';

  @override
  String get alarmTemplateStudy => 'Study';

  @override
  String get alarmTemplateMeeting => 'Meeting';

  @override
  String get alarmTemplateOther => 'Other';

  @override
  String alarmMonthlyOn(int day, String time) {
    return 'monthly on day $day $time';
  }

  @override
  String get calEventMenu => 'Event menu';

  @override
  String get calDeleteConfirmTitle => 'Delete event';

  @override
  String calDeleteConfirmBody(String title) {
    return 'Delete \'$title\'?';
  }

  @override
  String get calDeleted => 'Event deleted.';

  @override
  String get calMoved => 'Event moved.';

  @override
  String get calMovedTomorrow => 'Moved to tomorrow.';

  @override
  String get calCopyTomorrow => 'One more tomorrow, same time';

  @override
  String get calCopyNextWeek => 'One more next week, same time';

  @override
  String get calCopiedTomorrow => 'Added one more tomorrow at the same time.';

  @override
  String get calCopiedNextWeek => 'Added one more next week at the same time.';

  @override
  String get calWeekCopy => 'Bring over last week';

  @override
  String calWeekCopyHint(String from, String to) {
    return 'Adds the events from $from to $to on the same weekdays and times.';
  }

  @override
  String get calWeekCopyExists => 'Already there';

  @override
  String get calWeekCopySelectAll => 'Select all';

  @override
  String get calWeekCopySelectNone => 'Clear all';

  @override
  String calWeekCopySave(int count) {
    return 'Bring $count';
  }

  @override
  String calWeekCopyDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Brought over $count events',
      one: 'Brought over 1 event',
    );
    return '$_temp0';
  }

  @override
  String get calWeekCopyUndone => 'Undid bringing over events';

  @override
  String get calWeekCopyNone => 'No events last week to bring over';

  @override
  String get calWeekCopyAllThere => 'Last week\'s events are already here';

  @override
  String get calDeviceSource => 'Device calendar';

  @override
  String get calDeviceNote =>
      'This event is from your device calendar. Open it in the calendar app to edit or delete it.';

  @override
  String get calDeviceOpen => 'Open in calendar app';

  @override
  String get calDeviceOpenFailed => 'Couldn\'t open the calendar app.';

  @override
  String get commonUndo => 'Undo';

  @override
  String expensesTitleOf(String month) {
    return 'Money · $month';
  }

  @override
  String get tooltipScan => 'Scan receipt';

  @override
  String get incomeLabel => 'Income';

  @override
  String get expenseLabel => 'Spending';

  @override
  String get balanceLabel => 'Balance';

  @override
  String get categorySection => 'Spending by category';

  @override
  String get expenseListSection => 'Expenses';

  @override
  String get expensesEmpty => 'No expenses this month.';

  @override
  String get editExpense => 'Edit expense';

  @override
  String get merchantLabel => 'Merchant';

  @override
  String get ocrUnsupported => 'Receipt scan isn\'t available on this device.';

  @override
  String get ocrFailed => 'Couldn\'t read the receipt.';

  @override
  String get ocrLanguagePackMissing =>
      'The Korean OCR language pack is missing. Add Korean in Settings > Time & language > Language & region.';

  @override
  String get ocrProcessed => 'Receipt processed.';

  @override
  String get expenseSourceOcr => 'Receipt scan';

  @override
  String get expenseSourcePayment => 'Payment alert';

  @override
  String paymentCapturedOne(String merchant, String amount) {
    return 'Added $merchant $amount from a payment alert';
  }

  @override
  String paymentCapturedMany(int n) {
    return 'Added $n expenses from payment alerts';
  }

  @override
  String paymentCapturedNotif(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n expenses recorded automatically',
      one: '1 expense recorded automatically',
    );
    return '$_temp0';
  }

  @override
  String get addExpenseTitle => 'Add expense';

  @override
  String get amountRequired => 'Amount (required)';

  @override
  String get categoryHintExpense => 'Category (e.g. Food)';

  @override
  String get categoryLabel => 'Category';

  @override
  String get categoryCustom => 'Custom';

  @override
  String get categoryCustomHint => 'Category name';

  @override
  String get recurringMonthlyExpense => 'Monthly recurring';

  @override
  String get recurDayLabel => 'Day of month (1-31)';

  @override
  String get invalidRecurDay => 'Enter a day from 1 to 31.';

  @override
  String get invalidAmount => 'Please enter a valid amount.';

  @override
  String get addIncomeTitle => 'Add income';

  @override
  String get categoryHintIncome => 'Category (e.g. Salary)';

  @override
  String get editIncome => 'Edit income';

  @override
  String get wonSuffix => ' KRW';

  @override
  String get moneyDeleteConfirmTitle => 'Delete entry';

  @override
  String moneyDeleteConfirmBody(String label, String amount) {
    return 'Delete \'$label\' ($amount)?';
  }

  @override
  String incomeEditSavingNote(String amount) {
    return 'Changing the amount re-splits the $amount put into savings goals';
  }

  @override
  String incomeSavingReallocated(String before, String after) {
    return 'Savings goals now hold $after from this income instead of $before';
  }

  @override
  String moneyDeleteSavingNote(String amount) {
    return 'The $amount it put into savings goals will be taken out too.';
  }

  @override
  String get expenseDeleted => 'Expense deleted.';

  @override
  String get incomeDeleted => 'Income deleted.';

  @override
  String get moneyRepeatToday => 'Log again today';

  @override
  String get frequentMoneyTitle => 'Frequent entries';

  @override
  String get frequentMoneyHide => 'Hide';

  @override
  String get frequentMoneyMenuHint => 'Make a bundle or hide';

  @override
  String get frequentMoneyLearnTitle => 'Frequent entries';

  @override
  String get frequentMoneyLearnDesc =>
      'Shows expenses and incomes you logged at least twice in the last two months as tiles above the ledger. One tap logs it again today.';

  @override
  String frequentMoneyFact(String label, String amount, int count) {
    return '$label $amount · $count times';
  }

  @override
  String get routineLearnTitle => 'Logged together';

  @override
  String get routineLearnDesc =>
      'When you log the same expenses within two hours of each other on three or more days in 30 days, asks whether to save them as a bundle you log in one tap. Bundles appear first in Frequent entries and stay when you reset.';

  @override
  String routineAutoName(String slot) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'morning': 'Morning bundle',
      'lunch': 'Lunch bundle',
      'afternoon': 'Afternoon bundle',
      'evening': 'Evening bundle',
      'other': 'Late-night bundle',
    });
    return '$_temp0';
  }

  @override
  String routineOffer(String slot, String items) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'morning': 'in the morning',
      'lunch': 'at lunch',
      'afternoon': 'in the afternoon',
      'evening': 'in the evening',
      'other': 'late at night',
    });
    return 'You often log $items together $_temp0. Save them as a bundle you can log in one tap?';
  }

  @override
  String routineItemsTwo(String first, String second) {
    return '$first and $second';
  }

  @override
  String routineItemsThree(String first, String second, String third) {
    return '$first, $second and $third';
  }

  @override
  String get routineOfferKeep => 'Save';

  @override
  String get routineOfferNo => 'No thanks';

  @override
  String get routineDeclined => 'Won\'t suggest this bundle again';

  @override
  String routineCreated(String name, String josa) {
    return 'Made $name';
  }

  @override
  String routineTileSummary(String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$amount · $_temp0';
  }

  @override
  String routineRecorded(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$name: logged $_temp0';
  }

  @override
  String get routineMenuHint => 'Rename or remove the bundle';

  @override
  String get routineRename => 'Rename';

  @override
  String get routineNameLabel => 'Bundle name';

  @override
  String get routineUnbundle => 'Remove bundle';

  @override
  String routineUnbundled(String name, String josa) {
    return 'Removed $name';
  }

  @override
  String get routineMake => 'Make a bundle';

  @override
  String get routineMakeHint => 'Pick 2 to 5 entries to log together';

  @override
  String routineFact(String name, String items) {
    return '$name: $items';
  }

  @override
  String routineFactSeen(String slot, String items) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'morning': 'in the morning',
      'lunch': 'at lunch',
      'afternoon': 'in the afternoon',
      'evening': 'in the evening',
      'other': 'late at night',
    });
    return 'Often logged together $_temp0: $items';
  }

  @override
  String get recurringMonthlyIncome => 'Monthly recurring';

  @override
  String get recurringLearnTitle => 'Monthly repeats';

  @override
  String get recurringLearnDesc =>
      'When the same amount goes out or comes in around the same day every month, asks whether to make it a monthly repeat.';

  @override
  String recurringSuggestExpense(String name, String amount, int day) {
    return '$name $amount goes out around day $day every month. Make it a monthly repeat?';
  }

  @override
  String recurringSuggestIncome(String name, String amount, int day) {
    return '$name $amount comes in around day $day every month. Make it a monthly repeat?';
  }

  @override
  String get recurringRegister => 'Repeat';

  @override
  String get recurringDecline => 'No';

  @override
  String recurringRegistered(int day, String name, String amount) {
    return '$name $amount now repeats on day $day every month';
  }

  @override
  String get recurringRegisterUndone => 'Undid the monthly repeat';

  @override
  String get recurringDeclined => 'Won\'t ask about this one again';

  @override
  String recurringFactRegistered(int day, String name, String amount) {
    return '$name $amount on day $day every month (repeating)';
  }

  @override
  String recurringFactSuggested(int day, String name, String amount) {
    return '$name $amount around day $day every month (asking)';
  }

  @override
  String get recurringEventLearnTitle => 'Weekly events';

  @override
  String get recurringEventLearnDesc =>
      'When you add the same event on the same weekday and time a few weeks in a row, asks whether to make it repeat every week.';

  @override
  String recurringEventWhen(String weekday, String time) {
    return 'every $weekday at $time';
  }

  @override
  String recurringEventWhenAllDay(String weekday) {
    return 'every $weekday';
  }

  @override
  String recurringEventSuggest(String when, String title) {
    return '$title $when — make it repeat every week?';
  }

  @override
  String get recurringEventConvert => 'Repeat weekly';

  @override
  String recurringEventConverted(String title, String when) {
    return '$title now repeats $when';
  }

  @override
  String get recurringEventConvertUndone => 'Undid the weekly repeat';

  @override
  String get recurringEventDeclined => 'Won\'t ask about this event again';

  @override
  String recurringEventFactConverted(String when, String title) {
    return '$title $when (repeating)';
  }

  @override
  String recurringEventFactSuggested(String when, String title) {
    return '$title $when (asking)';
  }

  @override
  String get todayLabel => 'Today';

  @override
  String get yesterdayLabel => 'Yesterday';

  @override
  String get dayBeforeYesterdayLabel => '2 days ago';

  @override
  String get tomorrowLabel => 'Tomorrow';

  @override
  String get dayAfterTomorrowLabel => 'In 2 days';

  @override
  String dateHeaderMd(int m, int d) {
    return '$m/$d';
  }

  @override
  String vsLastMonth(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return 'vs last month: $nString KRW';
  }

  @override
  String get quickAdd10k => '+10k';

  @override
  String get quickAdd50k => '+50k';

  @override
  String get quickAdd100k => '+100k';

  @override
  String get quickEntry => 'Quick entry';

  @override
  String get shortcutExpense => 'Log expense';

  @override
  String get shortcutEvent => 'Add event';

  @override
  String get shortcutSearch => 'Search';

  @override
  String get quickExpenseTitle => 'What did you spend on?';

  @override
  String get quickIncomeTitle => 'Where did it come from?';

  @override
  String get quickEditCategories => 'Edit categories';

  @override
  String get quickDetailEntry => 'Full form';

  @override
  String get quickBackToCategories => 'Back to categories';

  @override
  String get quickChangeDate => 'Change date';

  @override
  String get quickPickDate => 'Pick a date…';

  @override
  String quickAmountLabel(String amount) {
    return 'Amount $amount';
  }

  @override
  String get quickFrequentAmounts => 'Frequent';

  @override
  String quickAddAmount(String amount) {
    return 'Add $amount';
  }

  @override
  String get quickMemoHintExpense => 'What was it for? (optional)';

  @override
  String get quickMemoHintIncome => 'Memo (optional)';

  @override
  String get incomeMemoLabel => 'Memo (optional)';

  @override
  String get quickBackspace => 'Delete last digit';

  @override
  String get quickClearAmount => 'Clear amount';

  @override
  String quickSaveButton(String amount) {
    return 'Log $amount';
  }

  @override
  String get quickEnterAmount => 'Enter an amount';

  @override
  String quickSaved(String label, String amount) {
    return 'Logged $label $amount';
  }

  @override
  String get quickVisibleSection => 'Shown categories';

  @override
  String get quickVisibleHint => 'Drag to reorder';

  @override
  String get quickAutoOrder => 'Sort the top row by time of day';

  @override
  String get quickAutoOrderHint =>
      'Within the top four, the categories you usually use around now come first';

  @override
  String get quickAddSection => 'Add categories';

  @override
  String get quickAddHint =>
      'Tap to add to the end of the list, tap again to remove';

  @override
  String get quickResetDefaults => 'Reset to default';

  @override
  String quickRemoveCategory(String label) {
    return 'Remove $label';
  }

  @override
  String quickReorder(String label) {
    return 'Reorder $label';
  }

  @override
  String get quickMoveUp => 'Move up';

  @override
  String get quickMoveDown => 'Move down';

  @override
  String get quickKeepOne => 'Keep at least one category';

  @override
  String get quickGroupFood => 'Food';

  @override
  String get quickGroupTransport => 'Transport';

  @override
  String get quickGroupShopping => 'Shopping';

  @override
  String get quickGroupHome => 'Home & bills';

  @override
  String get quickGroupHealth => 'Health';

  @override
  String get quickGroupLeisure => 'Leisure';

  @override
  String get quickGroupEducation => 'Education';

  @override
  String get quickGroupRelations => 'People';

  @override
  String get quickGroupWork => 'Work';

  @override
  String get quickGroupGifts => 'Allowance & gifts';

  @override
  String get quickGroupFinance => 'Finance';

  @override
  String get quickOrderLearnTitle => 'Quick entry category order';

  @override
  String get quickOrderLearnDesc =>
      'Puts the categories you usually use around this time at the front of the top row';

  @override
  String get quickOrderSlotMorning => 'mornings';

  @override
  String get quickOrderSlotLunch => 'lunchtime';

  @override
  String get quickOrderSlotAfternoon => 'afternoons';

  @override
  String get quickOrderSlotEvening => 'evenings';

  @override
  String get quickOrderSlotNight => 'late nights';

  @override
  String get quickOrderWeekdays => 'weekdays';

  @override
  String get quickOrderWeekends => 'weekends';

  @override
  String quickOrderSlotPair(String slots, String category) {
    return '$category in $slots';
  }

  @override
  String quickOrderFact(String days, String pairs) {
    return 'On $days: $pairs first in the top row';
  }

  @override
  String quickOrderFactIncome(String days, String pairs) {
    return 'Income on $days: $pairs first in the top row';
  }

  @override
  String get amountStepsLearnTitle => 'Amount buttons';

  @override
  String get amountStepsLearnDesc =>
      'Fits the quick entry amount buttons to the amounts you usually log in each category';

  @override
  String amountStepsFact(String category, String amount, String steps) {
    return '$category: usually $amount, buttons $steps';
  }

  @override
  String get memoSuggestLearnTitle => 'Memo suggestions';

  @override
  String get memoSuggestLearnDesc =>
      'Shows the memos you often use for each category under the quick entry memo field';

  @override
  String memoSuggestFactExpense(String category, String memos) {
    return 'Frequent $category: $memos';
  }

  @override
  String memoSuggestFactIncome(String category, String memos) {
    return 'Frequent $category memos: $memos';
  }

  @override
  String get budgetSectionTitle => 'Monthly budget';

  @override
  String get budgetSetCta => 'Set a budget';

  @override
  String get budgetOverLabel => 'Over budget';

  @override
  String get budgetEditTitle => 'Budget settings';

  @override
  String get budgetOverallLabel => 'Overall monthly budget';

  @override
  String get budgetCategorySection => 'Category budgets';

  @override
  String get budgetAddCategory => 'Add category budget';

  @override
  String budgetRemaining(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return '$nString KRW left';
  }

  @override
  String widgetTasksLeft(int n) {
    return '$n tasks left today';
  }

  @override
  String get widgetAllDone => 'All done for today!';

  @override
  String get widgetMoneyLabel => 'This month';

  @override
  String widgetPercent(int n) {
    return '$n%';
  }

  @override
  String widgetSpentWithBudget(int spent, int budget) {
    final intl.NumberFormat spentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String spentString = spentNumberFormat.format(spent);
    final intl.NumberFormat budgetNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String budgetString = budgetNumberFormat.format(budget);

    return '$spentString / budget $budgetString KRW';
  }

  @override
  String get widgetQuickMore => 'More';

  @override
  String widgetQuickDesc(String category) {
    return 'Log $category expense';
  }

  @override
  String get monthlyTrendSection => 'Monthly trend';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchHint => 'Search events, money, goals';

  @override
  String get searchEmptySub =>
      'Find events, expenses, income, goals, and tasks by partial words.';

  @override
  String get kindEvent => 'Event';

  @override
  String get kindExpense => 'Expense';

  @override
  String get kindIncome => 'Income';

  @override
  String get kindGoal => 'Goal';

  @override
  String get kindTask => 'Task';

  @override
  String get kindAlarm => 'Alarm';

  @override
  String get quickKindBarLabel => 'Choose what to add';

  @override
  String get searchFilterAll => 'All';

  @override
  String searchCount(String label, String count) {
    return '$label $count';
  }

  @override
  String searchDateTime(String date, String time) {
    return '$date, $time';
  }

  @override
  String get searchClear => 'Clear search';

  @override
  String get searchNoResultTitle => 'Nothing found';

  @override
  String get searchNoResultSub => 'Try part of a word or a different word.';

  @override
  String get searchRecentTitle => 'Recent searches';

  @override
  String get searchRecentClearAll => 'Clear all';

  @override
  String searchRecentRemove(String query) {
    return 'Remove \'$query\'';
  }

  @override
  String get searchItemGone =>
      'Couldn\'t find this item. It may have been deleted.';

  @override
  String get rewardsTitle => 'Rewards';

  @override
  String xpStat(int a, int b) {
    return 'Tasks $a · Goals $b achieved';
  }

  @override
  String get badgesSection => 'Badges';

  @override
  String get badgeUnlocked => 'Unlocked';

  @override
  String get badgeLocked => 'Locked';

  @override
  String get badgeFirstTask => 'First task done';

  @override
  String get badgeTenTasks => '10 tasks done';

  @override
  String get badgeFirstGoal => 'First goal achieved';

  @override
  String get nudgeTitle => 'Alerts';

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get nudgeEmptyTitle => 'No alerts yet';

  @override
  String get nudgeEmptySub => 'Your coach nudges you when a goal goes quiet.';

  @override
  String get moodTrendTitle => 'Mood trend';

  @override
  String get moodEmptyTitle => 'Not enough mood logs yet';

  @override
  String get moodNeedMore => 'Log your mood at least twice to see the trend.';

  @override
  String get archiveTitle => 'Completed & abandoned';

  @override
  String get archiveEmptyTitle => 'Archive is empty';

  @override
  String get archiveEmptySub => 'Finished and abandoned goals gather here.';

  @override
  String get statusNotStarted => 'Not started';

  @override
  String get statusActive => 'In progress';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusAbandoned => 'Abandoned';

  @override
  String get savingAllocTitle => 'Savings allocation';

  @override
  String get stratWaterfall => 'Priority (waterfall)';

  @override
  String get stratRatio => 'Ratio';

  @override
  String get stratEven => 'Even';

  @override
  String get stratManual => 'Manual';

  @override
  String get allocNoGoals => 'No top-level saving goals.';

  @override
  String get allocEvenDesc =>
      'Income is split evenly across active saving goals.';

  @override
  String get allocManualDesc =>
      'No auto split - deposit manually in goal details.';

  @override
  String get weightLabel => 'Weight';

  @override
  String get addGoalTitle => 'Add goal';

  @override
  String get typePrefix => 'Type: ';

  @override
  String get deadlineBtn => 'Deadline';

  @override
  String get enterGoalTitle => 'Please enter a goal title.';

  @override
  String get enterTargetAmount => 'Saving goals need a target amount.';

  @override
  String overdueBannerN(int n) {
    return '$n overdue tasks';
  }

  @override
  String get doneMsg => 'Done!';

  @override
  String get failMsg => 'Failed. Please try again.';

  @override
  String get errorMsg => 'Something went wrong. Please try again.';

  @override
  String ampmRegisteredAm(int hour) {
    return 'Saved $hour o\'clock as AM';
  }

  @override
  String ampmRegisteredPm(int hour) {
    return 'Saved $hour o\'clock as PM';
  }

  @override
  String get ampmToAm => 'Make it AM';

  @override
  String get ampmToPm => 'Make it PM';

  @override
  String get fixHint => 'Fix what was just saved';

  @override
  String get fixToToday => 'To today';

  @override
  String get fixToYesterday => 'To yesterday';

  @override
  String get fixToTomorrow => 'To tomorrow';

  @override
  String get fixMovedToday => 'Moved to today';

  @override
  String get fixMovedYesterday => 'Moved to yesterday';

  @override
  String get fixMovedTomorrow => 'Moved to tomorrow';

  @override
  String get fixClearEnd => 'Remove end time';

  @override
  String get fixEndCleared => 'Removed the end time';

  @override
  String fixCategory(String category) {
    return 'Category: $category';
  }

  @override
  String fixCategoryChanged(String category, String particle) {
    return 'Category changed to $category$particle';
  }

  @override
  String ampmChanged(String time, String particle) {
    return 'Changed to $time$particle';
  }

  @override
  String get learnAmpmTitle => 'AM or PM';

  @override
  String get learnAmpmDesc =>
      'When you flip AM/PM from the result notice, that hour goes in the way you chose next time. If the sentence says AM or PM, it follows the sentence';

  @override
  String learnAmpmFact(int hour, String when) {
    return 'Reads $hour o\'clock as $when';
  }

  @override
  String get learnAmpmDawn => 'early morning';

  @override
  String get learnAmpmMorning => 'morning';

  @override
  String get learnAmpmForenoon => 'late morning';

  @override
  String get learnAmpmNoon => 'noon';

  @override
  String get learnAmpmAfternoon => 'afternoon';

  @override
  String get learnAmpmEvening => 'evening';

  @override
  String get learnAmpmNight => 'night';

  @override
  String get offlineDone => 'Saved offline.';

  @override
  String resEditedEvent(String title, String when) {
    return 'Changed $title · $when';
  }

  @override
  String resEditedExpense(String label, String when, String amount) {
    return 'Changed the $label expense · $amount $when';
  }

  @override
  String resEditedIncome(String label, String amount) {
    return 'Changed the $label income · $amount';
  }

  @override
  String resEditedAlarm(String when) {
    return 'Changed the alarm · $when';
  }

  @override
  String resEditedAlarmLabeled(String label, String when) {
    return 'Changed alarm \'$label\' · $when';
  }

  @override
  String resDeletedEvent(String when, String title) {
    return 'Deleted $title $when';
  }

  @override
  String resDeletedExpense(String when, String label, String amount) {
    return 'Deleted the $label $amount expense $when';
  }

  @override
  String resDeletedIncome(String label, String amount) {
    return 'Deleted the $label $amount income';
  }

  @override
  String resDeletedAlarm(String when) {
    return 'Turned off the $when alarm';
  }

  @override
  String resDeletedAlarmLabeled(String when, String label) {
    return 'Turned off alarm \'$label\' ($when)';
  }

  @override
  String resEditedShort(String title) {
    return '$title changed';
  }

  @override
  String resDeletedShort(String title) {
    return '$title deleted';
  }

  @override
  String resUndoneShort(String title) {
    return '$title undone';
  }

  @override
  String get editKindEvent => 'event';

  @override
  String get editKindExpense => 'expense';

  @override
  String get editKindIncome => 'income';

  @override
  String get editKindAlarm => 'alarm';

  @override
  String editNotFound(String hint, String kind) {
    return 'Couldn\'t find a $kind matching \'$hint\', so nothing changed';
  }

  @override
  String editNotFoundNoHint(String kind) {
    return 'Couldn\'t find the $kind, so nothing changed';
  }

  @override
  String get editNotChosen => 'Nothing was picked, so nothing changed';

  @override
  String get editNoChange =>
      'Couldn\'t tell what to change it to, so it was left as is';

  @override
  String get editNothingToUndo => 'There\'s no recent input to undo';

  @override
  String editChooseTitle(String kind) {
    return 'Which $kind should I change?';
  }

  @override
  String deleteChooseTitle(String kind) {
    return 'Which $kind should I delete?';
  }

  @override
  String get offlineFail =>
      'Offline - couldn\'t parse. Include an amount or time, or use the + buttons in each tab.';

  @override
  String get offlineFallbackDone =>
      'Couldn\'t reach the server — handled on your device.';

  @override
  String get gateFallbackDone =>
      'Server limit reached — handled on your device.';

  @override
  String get spendLegendLess => 'Less';

  @override
  String get spendLegendMore => 'More';

  @override
  String resCalendar(String when, String title) {
    return 'Added $title $when';
  }

  @override
  String resCalendarUsualLength(String when, String title, String length) {
    return 'Added $title $when, $length as usual';
  }

  @override
  String resUsualLengthShort(String length) {
    return '$length as usual';
  }

  @override
  String get evOpen => 'Show why';

  @override
  String get evOpenHint => 'See where each saved value came from';

  @override
  String get evTitle => 'How your sentence was read';

  @override
  String get evTagline =>
      'The language model only interprets; the app checks every value it saves.';

  @override
  String get evOriginServer =>
      'Read by the server\'s language model; the app recomputed dates and times on this device';

  @override
  String get evOriginDeviceModel =>
      'Read by the on-device language model; the app computed dates, times and amounts';

  @override
  String get evOriginDeviceRules =>
      'Read by the app\'s rules on this device, without a language model';

  @override
  String evTypedAs(String typed) {
    return 'You typed \"$typed\"; the app tidied spacing, short forms and typos and read it as';
  }

  @override
  String get evOriginPhoto =>
      'The server interpreted the text recognized from your photo';

  @override
  String get evSentence => 'Your sentence';

  @override
  String get evSentencePhoto => 'Text from the photo';

  @override
  String get evSaved => 'What was saved';

  @override
  String get evNothingSaved => 'Nothing was saved';

  @override
  String get evChanges => 'Fixed to match your sentence';

  @override
  String get evNoChanges =>
      'Nothing needed fixing. Saved just as you wrote it.';

  @override
  String get evSpanDate => 'Date';

  @override
  String get evSpanTime => 'Time';

  @override
  String get evSpanAmount => 'Amount';

  @override
  String get evSpanWhat => 'What';

  @override
  String get evSpanRepeat => 'Repeat';

  @override
  String get evSpanCue => 'Clue';

  @override
  String get evKindCalendar => 'Event';

  @override
  String get evKindExpense => 'Expense';

  @override
  String get evKindIncome => 'Income';

  @override
  String get evKindAlarm => 'Alarm';

  @override
  String get evKindMood => 'Mood';

  @override
  String get evKindTask => 'Completed task';

  @override
  String get evKindGoal => 'Goal';

  @override
  String get evFieldTitle => 'Name';

  @override
  String get evFieldDate => 'Date';

  @override
  String get evFieldTime => 'Time';

  @override
  String get evFieldEnd => 'Ends';

  @override
  String get evFieldAmount => 'Amount';

  @override
  String get evFieldCategory => 'Category';

  @override
  String get evFieldRepeat => 'Repeats';

  @override
  String get evFieldRecurDay => 'Monthly on';

  @override
  String get evAllDay => 'All day';

  @override
  String get evDefaultName => 'Default name';

  @override
  String get evRepeatDaily => 'Every day';

  @override
  String get evRepeatWeekly => 'Every week';

  @override
  String get evRepeatMonthly => 'Every month';

  @override
  String evDayOfMonth(String day) {
    return 'day $day';
  }

  @override
  String evSrcSentence(String phrase) {
    return 'From “$phrase” in your sentence';
  }

  @override
  String evSrcComputed(String phrase, String value) {
    return '“$phrase” → $value';
  }

  @override
  String get evHowClock => 'computed from today';

  @override
  String get evHowMatches => 'matches your words';

  @override
  String get evSrcAmpmGuess =>
      'You didn\'t say AM or PM, so the more usual one was picked. The button on the result flips it.';

  @override
  String evSrcAmpmCue(String cue) {
    return 'AM/PM picked from the word “$cue”';
  }

  @override
  String get evSrcLearned => 'AM/PM follows a correction you made before';

  @override
  String evSrcCategoryCue(String cue) {
    return 'Category picked from the word “$cue”';
  }

  @override
  String evSrcUsualLength(String length) {
    return 'You didn\'t say when it ends, so your usual length ($length) was used';
  }

  @override
  String get evSrcInherited =>
      'No date in this part, so it follows the one before';

  @override
  String get evSrcPastSpend =>
      'Already spent, so it\'s recorded today rather than on a future date';

  @override
  String get evSrcToday => 'No date given, so it\'s recorded today';

  @override
  String get evSrcReceiptToday =>
      'Receipts are recorded today, not on the printed date';

  @override
  String get evSrcAllDay => 'No time given, so it\'s all day';

  @override
  String get evSrcRemoved =>
      'There\'s no time in your sentence, so it was cleared';

  @override
  String get evSrcDefaultName => 'No name given, so the default is used';

  @override
  String get evSrcRuleFilled => 'Filled in from your sentence';

  @override
  String get evSrcModel =>
      'Not word for word in your sentence, so it was guessed from context. Tell us below if it\'s wrong.';

  @override
  String evNoteInventedTime(String time) {
    return 'A time ($time) that isn\'t in your sentence was removed and the event saved as all day';
  }

  @override
  String get evNoteAmountlessExpense =>
      'There\'s no amount in your sentence, so it was saved as an event instead of an expense';

  @override
  String get evNoteAmountlessIncome =>
      'There\'s no amount in your sentence, so it was saved as an event instead of income';

  @override
  String get evNoteAmountlessDropped =>
      'There\'s no amount in your sentence, so no money record was saved';

  @override
  String evNoteDate(String change) {
    return 'Recomputed the date from today: $change';
  }

  @override
  String evNoteYear(String change) {
    return 'Fixed the year: $change';
  }

  @override
  String evNotePastSpend(String change) {
    return 'Already spent, so recorded today instead of a future date: $change';
  }

  @override
  String evNoteTime(String change) {
    return 'Re-read the time from your sentence: $change';
  }

  @override
  String evNoteRelative(String change) {
    return 'Worked out words like \'in 30 minutes\' from the current time: $change';
  }

  @override
  String evNoteRecurDay(String day) {
    return 'Filled in the monthly day from your sentence: day $day';
  }

  @override
  String evNoteAmount(String change) {
    return 'Recomputed the amount from your sentence: $change';
  }

  @override
  String evNoteGhostAmount(String amount) {
    return 'Removed a record whose amount ($amount) isn\'t in your sentence';
  }

  @override
  String get evNoteAlarmToCalendar =>
      'You didn\'t ask for an alarm, so it was saved as an event';

  @override
  String get evNoteExpenseToIncome =>
      'Your sentence is about money coming in, so it was saved as income';

  @override
  String get evNoteCalendarDropped =>
      'Your sentence doesn\'t ask for anything, so no event was saved';

  @override
  String evNoteTitle(String change) {
    return 'Replaced a name that isn\'t in your sentence: $change';
  }

  @override
  String get evNoteZeroAmount => 'The amount was 0, so it wasn\'t saved';

  @override
  String get evNoValue => 'none';

  @override
  String lengthHours(int h) {
    return '$h hr';
  }

  @override
  String lengthMinutes(int m) {
    return '$m min';
  }

  @override
  String lengthHoursMinutes(int h, int m) {
    return '$h hr $m min';
  }

  @override
  String get eventLengthLearnTitle => 'Event length';

  @override
  String get eventLengthLearnDesc =>
      'Fills in the end time of an event you gave only a start time for, using how long it usually takes.';

  @override
  String eventLengthFact(String title, String particle, String length) {
    return '$title usually takes $length';
  }

  @override
  String get eventTitlesLearnTitle => 'Frequent events';

  @override
  String get eventTitlesLearnDesc =>
      'Shows the event titles you use most first in quick entry and the event form.';

  @override
  String eventTitlesFact(String titles) {
    return 'Frequent events: $titles';
  }

  @override
  String resExpense(String when, String label, String amount) {
    return 'Logged $label $amount expense $when';
  }

  @override
  String resIncome(String label, String amount) {
    return 'Logged $label $amount income';
  }

  @override
  String resAlarm(String when) {
    return 'Alarm set for $when';
  }

  @override
  String resAlarmLabeled(String when, String label) {
    return 'Alarm \'$label\' set for $when';
  }

  @override
  String get resMood => 'Logged today\'s mood';

  @override
  String resTask(String title) {
    return 'Marked \'$title\' as done';
  }

  @override
  String resMany(int n, String list) {
    return 'Saved $n items · $list';
  }

  @override
  String resMore(int n) {
    return '+$n more';
  }

  @override
  String resAlarmShort(String when) {
    return 'alarm $when';
  }

  @override
  String get resMoodShort => 'mood';

  @override
  String resTaskShort(String title) {
    return '$title done';
  }

  @override
  String resGoalShort(String title) {
    return 'goal \'$title\'';
  }

  @override
  String get resUndone => 'Undid what was just saved';

  @override
  String resUndoneWithSaving(String amount) {
    return 'Undid it, including $amount put into savings goals';
  }

  @override
  String gateLimitDaily(String time) {
    return 'Daily limit reached. Resets at $time.';
  }

  @override
  String gateLimitMonthly(String date) {
    return 'Monthly limit reached. Resets on $date.';
  }

  @override
  String get gateFeatureLocked =>
      'Not available on your current plan. See Settings > Account.';

  @override
  String get decomposeFailedGeneric =>
      'Couldn\'t plan the goal. Please try again in a moment.';

  @override
  String get setLanguage => 'Language';

  @override
  String get langKorean => '한국어';

  @override
  String get langEnglish => 'English';

  @override
  String get langSystem => 'System default';

  @override
  String get templateLoadedMsg =>
      'Loaded a template. Select the tasks you want and confirm.';

  @override
  String levelShort(int level) {
    return 'Lv.$level';
  }

  @override
  String xpAmount(int xp) {
    return '$xp XP';
  }

  @override
  String get calAllDay => 'All day';

  @override
  String get ddayToday => 'Today';

  @override
  String ddayBefore(int days) {
    return '${days}d left';
  }

  @override
  String ddayAfter(int days) {
    return '${days}d overdue';
  }

  @override
  String get dueTomorrow => 'Tomorrow';

  @override
  String get taskDoneXp => 'Done! +10 XP';

  @override
  String get taskMarkDone => 'Mark done';

  @override
  String get taskMarkUndone => 'Mark not done';

  @override
  String get taskMoveToday => 'Move to today';

  @override
  String get taskMovedToday => 'Moved to today.';

  @override
  String get taskMoveTomorrow => 'Tomorrow';

  @override
  String get taskMovedTomorrow => 'Moved to tomorrow.';

  @override
  String get taskMoveDayLater => 'A day later';

  @override
  String get taskMovedDayLater => 'Moved a day later.';

  @override
  String get taskScheduleEvent => 'Add to calendar';

  @override
  String get taskDeleted => 'Task deleted.';

  @override
  String get goalDoneXp => 'Goal achieved! +100 XP 🎉';

  @override
  String get addIncomeBtn => 'Add income';

  @override
  String get addExpenseBtn => 'Add expense';

  @override
  String get allListSection => 'All activity';

  @override
  String get incomeListSection => 'Income history';

  @override
  String get historyEmpty => 'No activity this month.';

  @override
  String get incomesEmpty => 'No income this month.';

  @override
  String get tasksSection => 'Tasks';

  @override
  String get otherCategory => 'Other';

  @override
  String moreTasksN(int n) {
    return '+$n more tasks';
  }

  @override
  String streakDaysChip(int n) {
    return '$n-day streak';
  }

  @override
  String streakWeekChip(int n) {
    return '${n}x this week';
  }

  @override
  String get setOfflineModel => 'Offline AI model';

  @override
  String get setOfflineModelOff =>
      'Handle basic inputs without network (~284MB)';

  @override
  String get setOfflineModelOn => 'Installed · offline input processing active';

  @override
  String get modelDownloadBtn => 'Download';

  @override
  String get modelDownloadDone => 'Offline model installed!';

  @override
  String get modelDownloadFail => 'Download failed. Please check your network.';

  @override
  String get modelDeleted => 'Offline model removed.';

  @override
  String get setLicenses => 'Open source licenses';

  @override
  String get setLicensesSub => 'Notices for packages, fonts, and the AI model';

  @override
  String get setImportPick => 'Choose file';

  @override
  String get setAppLock => 'App lock';

  @override
  String get setAppLockSub =>
      'Confirm with biometrics or device lock at app start';

  @override
  String get appLockReason => 'Verify it\'s you to unlock D-AI-LY';

  @override
  String get appLockLockedMsg => 'The app is locked';

  @override
  String get appLockUnlockBtn => 'Unlock';

  @override
  String get inputAlarmDefaultLabel => 'Alarm';

  @override
  String get alarmsEmpty => 'No alarms set';

  @override
  String get alarmsEmptySub =>
      'Type something like \'wake me at 7\' or tap + to set one, and it shows up here';

  @override
  String get alarmsAdd => 'Set an alarm';

  @override
  String get alarmTurnOff => 'Turn off alarm';

  @override
  String get alarmTurnedOff => 'Alarm turned off.';

  @override
  String get alarmRestored => 'Alarm set again';

  @override
  String get alarmUnavailable =>
      'Couldn\'t set the alarm on this device. If notifications are off, turn on D-AI-LY notifications in system settings.';

  @override
  String get photoScheduleTooltip => 'Add events from a photo';

  @override
  String get photoScheduleTitle => 'Classes found in the timetable';

  @override
  String get photoScheduleHint =>
      'Pick the classes to save. They repeat every week on the same day and time.';

  @override
  String photoScheduleSave(int count) {
    return 'Save $count';
  }

  @override
  String photoScheduleSaved(int count) {
    return 'Saved $count events.';
  }

  @override
  String photoScheduleSavedSkipped(int count, int skipped) {
    return 'Saved $count events. Skipped $skipped already in your calendar.';
  }

  @override
  String get photoScheduleAllExisting =>
      'The selected classes are already in your calendar.';

  @override
  String get photoScheduleFailed => 'Couldn\'t read the photo.';

  @override
  String weekdayShort(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      '1': 'Mon',
      '2': 'Tue',
      '3': 'Wed',
      '4': 'Thu',
      '5': 'Fri',
      '6': 'Sat',
      'other': 'Sun',
    });
    return '$_temp0';
  }

  @override
  String weekdayLong(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      '1': 'Monday',
      '2': 'Tuesday',
      '3': 'Wednesday',
      '4': 'Thursday',
      '5': 'Friday',
      '6': 'Saturday',
      'other': 'Sunday',
    });
    return '$_temp0';
  }

  @override
  String get photoScheduleTitleEvents => 'Events found in the photo';

  @override
  String get photoScheduleHintEvents => 'Pick the events to save.';

  @override
  String photoScheduleUntimed(String names) {
    return 'Classes without a time are not saved: $names';
  }

  @override
  String get photoScheduleNotFound => 'No events found in the photo.';

  @override
  String get diaryTooltip => 'One-line diary';

  @override
  String get diaryTitle => 'One-line diary';

  @override
  String get diaryHint =>
      'e.g. Lunch gimbap 4,000 won, went to the gym, tomorrow 9am meeting prep is stressful';

  @override
  String get diaryAnalyze => 'Organize';

  @override
  String diarySave(int count) {
    return 'Save $count';
  }

  @override
  String diarySaved(int count) {
    return 'Saved $count items from your diary.';
  }

  @override
  String get diaryFoundOnline =>
      'Found in your diary — keep only what to save.';

  @override
  String get diaryFoundOffline =>
      'Offline, found on this device — keep only what to save.';

  @override
  String get diaryNothingFound => 'No spending, tasks, events or mood found.';

  @override
  String get diaryFailed => 'Couldn\'t organize the diary.';

  @override
  String get diaryKindExpense => 'Spending';

  @override
  String get diaryKindIncome => 'Income';

  @override
  String get diaryKindTask => 'Task done';

  @override
  String get diaryKindEvent => 'Event';

  @override
  String get diaryKindMood => 'Today\'s mood';

  @override
  String planContextBusy(String days) {
    return 'Avoided your busy days ($days)';
  }

  @override
  String planContextPreferred(String days) {
    return 'Placed on days you usually finish tasks ($days)';
  }

  @override
  String get planContextSmall =>
      'Split into smaller tasks since recent completion was low';

  @override
  String get viewMonth => 'Month';

  @override
  String get viewWeek => 'Week';

  @override
  String get viewThreeDay => '3 days';

  @override
  String get viewList => 'List';

  @override
  String get moneyViewList => 'History';

  @override
  String get moneyViewCalendar => 'Calendar';

  @override
  String get moneyViewCategory => 'Categories';

  @override
  String get moneyViewWeekly => 'Weekly';

  @override
  String get a11yPrevRange => 'Previous';

  @override
  String get a11yNextRange => 'Next';

  @override
  String get agendaEmpty => 'No events in the next 30 days.';

  @override
  String get moneyDayEmpty => 'No spending this day.';

  @override
  String weekNth(int n) {
    return 'Week $n';
  }

  @override
  String weekCount(int count) {
    return '$count items';
  }

  @override
  String weekTopCategory(String category) {
    return 'Top: $category';
  }

  @override
  String get reportReadyNotification => 'Your weekly review is ready.';

  @override
  String reportSpent(String amount) {
    return 'You spent $amount this week.';
  }

  @override
  String reportSpendUp(String amount) {
    return 'That\'s $amount more than last week.';
  }

  @override
  String reportSpendDown(String amount) {
    return 'That\'s $amount less than last week.';
  }

  @override
  String reportTopCategory(String category) {
    return 'Top category: \'$category\'.';
  }

  @override
  String reportTasks(int planned, int done) {
    return 'You finished $done of $planned tasks.';
  }

  @override
  String reportBusyDay(String day) {
    return '$day was your busiest day.';
  }

  @override
  String reportLowMoodDay(String day) {
    return 'Your mood was lowest on $day.';
  }

  @override
  String reportSuggestBusyMood(String day) {
    return 'Try dropping one event on $day next week.';
  }

  @override
  String get reportSuggestSmaller =>
      'Try splitting next week\'s tasks a bit smaller.';

  @override
  String reportSuggestSpend(String category) {
    return 'Could you cut \'$category\' spending just once next week?';
  }

  @override
  String get reportSuggestKeep => 'Keep this week\'s rhythm going next week.';

  @override
  String get reportTitle => 'Weekly review';

  @override
  String get reportTooltip => 'Weekly review';

  @override
  String get reportEmptyTitle => 'No reviews yet';

  @override
  String get reportEmpty =>
      'Once you have records, you\'ll get a review of the past week from Sunday evening on.';

  @override
  String get reportThisWeekSoFar => 'See this week so far';

  @override
  String get reportInProgress => 'In progress';

  @override
  String get reportNextWeek => 'For next week';

  @override
  String get reportFromTemplate => 'Basic review made on this device.';

  @override
  String get reportStatSpend => 'Spent';

  @override
  String get reportStatTasks => 'Done';

  @override
  String get reportStatMood => 'Mood';

  @override
  String get reportStatEvents => 'Events';

  @override
  String get reportNoData => 'No records this week.';

  @override
  String calReminderSoon(String time, int minutes) {
    return 'Starts at $time · $minutes min reminder';
  }

  @override
  String get calReminderAllDay => 'All-day event tomorrow';

  @override
  String get notifTaskDone => 'Done';

  @override
  String get notifTaskTomorrow => 'Tomorrow';

  @override
  String get notifRemindLater => 'Remind in 30 min';

  @override
  String get notifReply => 'Reply';

  @override
  String get notifReplySend => 'Send';

  @override
  String get notifReplyHint => 'One line is enough';

  @override
  String get notifOpenCalendar => 'See events';

  @override
  String get notifRecord => 'Record';

  @override
  String get eveningPromptTitle => 'Wrap up the day';

  @override
  String get eveningPromptBody =>
      'Tell me in one line what you spent or did today';

  @override
  String get morningBriefTitle => 'Good morning';

  @override
  String morningBriefEvents(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n events today',
      one: '1 event today',
    );
    return '$_temp0';
  }

  @override
  String morningBriefTasks(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n tasks',
      one: '1 task',
    );
    return '$_temp0';
  }

  @override
  String morningBriefBudgetLeft(int p) {
    return '$p% of this month\'s budget left';
  }

  @override
  String get morningBriefBudgetOver => 'Over this month\'s budget';

  @override
  String get morningBriefEmpty => 'Nothing planned today. Want to add one?';

  @override
  String get setPrivacy => 'Privacy policy';

  @override
  String get setPrivacySub =>
      'What stays on the device, what the server sees, and for how long';

  @override
  String get setPrivacyKoreanOnly =>
      'This policy is available in Korean only for now.';

  @override
  String get setWipe => 'Erase all data on this device';

  @override
  String get setWipeSub =>
      'Deletes events, spending, goals, moods, input history, and on-device backups';

  @override
  String get setWipeConfirmTitle => 'Erase all data on this device?';

  @override
  String get setWipeConfirmBody =>
      'Events, spending, income and budgets, goals and tasks, moods, input history, recent searches, weekly reviews, scheduled notifications, and backup files on this device will be deleted.\n\nApp settings and the offline model are kept. The server sync copy is deleted when you turn sync off or delete your account.\n\nTo keep your data, first use \'Export data\' to save a file outside this device.';

  @override
  String get setWipeContinue => 'Continue';

  @override
  String get setWipeFinalTitle => 'This cannot be undone';

  @override
  String get setWipeFinalBody =>
      'Erased data can only be restored from a backup file saved outside this device. Erase everything?';

  @override
  String get setWipeAction => 'Erase all';

  @override
  String get setWipeDone => 'All data on this device was erased';

  @override
  String get chatImportTooltip => 'Find records in a chat';

  @override
  String get chatImportTitle => 'Find records in a chat';

  @override
  String get chatImportHint =>
      'Paste a KakaoTalk or DM conversation, or pick screenshots. Only agreed plans and money you paid or received are found. Screenshots are read on the device and names are never sent to the server.';

  @override
  String get chatPasteLabel => 'Paste a conversation';

  @override
  String get chatPickScreenshots => 'Pick screenshots';

  @override
  String get chatFind => 'Find';

  @override
  String get chatWhoTitle => 'Which one is you?';

  @override
  String get chatWhoHint =>
      'The name you pick is remembered on this device only.';

  @override
  String get chatWhoNone => 'I\'m not in this chat';

  @override
  String get chatPreviewTitle => 'Found in the chat';

  @override
  String get chatPreviewHint =>
      'Only agreed plans and money you paid or received. Pick what to save.';

  @override
  String chatBaseDay(String day) {
    return 'The chat has no dates, so $day was used as the reference.';
  }

  @override
  String get chatBaseDayChange => 'Change date';

  @override
  String chatSave(int count) {
    return 'Save $count';
  }

  @override
  String chatSaved(int count) {
    return 'Saved $count from the chat.';
  }

  @override
  String get chatNothing =>
      'No plans or payments to record were found in the chat.';

  @override
  String get chatReadFailed => 'Couldn\'t read the chat. Please try again.';

  @override
  String get chatEmpty =>
      'No conversation found. Use a screenshot that shows messages, or paste the chat text.';

  @override
  String get chatSpeakerMe => 'Me';

  @override
  String get chatSpeakerOther => 'Them';

  @override
  String chatNoteDateFromPhrase(String phrase, String day) {
    return '\'$phrase\' counted from the chat on $day';
  }

  @override
  String chatNoteDateIsMessageDay(String day) {
    return 'No day was named, so the chat day ($day) was used';
  }

  @override
  String chatNoteDateFromModel(String phrase) {
    return '\'$phrase\' couldn\'t be computed by rules, so the model\'s date was used';
  }

  @override
  String chatNoteTimeRemoved(String time) {
    return 'Removed $time, which isn\'t in the chat; saved as all-day';
  }

  @override
  String chatNoteShare(String total, String count) {
    return 'Your share: $total won split $count ways';
  }

  @override
  String chatDropped(int count) {
    return 'Left out $count that didn\'t match an amount or date in the chat.';
  }

  @override
  String chatOfferClipboard(String text) {
    return 'Copied chat: \'$text\'';
  }

  @override
  String chatOfferShared(String text) {
    return 'Shared chat: \'$text\'';
  }

  @override
  String get chatOfferAction => 'Find in chat';

  @override
  String get shareImageChat => 'Read as a chat screenshot';

  @override
  String get expenseSourceChat => 'Chat';

  @override
  String get chatCaptureRegion => 'Capture from screen';

  @override
  String get chatPasteCapture => 'Paste copied capture';

  @override
  String get chatOpenFile => 'Open chat file';

  @override
  String get chatCaptureHintMac =>
      'If you copied a capture with ⌘⇧⌃4, press ⌘V to read it.';

  @override
  String get chatNoClipboardImage =>
      'No capture on the clipboard. Select the chat with ⌘⇧⌃4, then try again.';

  @override
  String get chatCapturePermission =>
      'Couldn\'t capture the screen. Allow D-AI-LY in System Settings > Privacy & Security > Screen & System Audio Recording.';

  @override
  String get chatFileUnreadable =>
      'This file can\'t be read. Use a txt or csv file from KakaoTalk\'s chat export, or a screenshot.';

  @override
  String chatTrimmed(int count) {
    return 'The chat is long, so the first $count messages were skipped and only the recent part was read.';
  }

  @override
  String get chatAlreadySaved => 'Already saved';

  @override
  String chatAlreadyHint(int count) {
    return '$count already saved, so they\'re unchecked. Check them to save again.';
  }

  @override
  String get exhibitLog => 'Exhibition log';

  @override
  String get exhibitLogSub =>
      'While on, typed sentences and what was saved or corrected stay on this device only. Export them after the exhibition for evaluation and on-device model retraining';

  @override
  String exhibitLogCount(int inputs, int fixes) {
    return '$inputs inputs · $fixes corrections';
  }

  @override
  String get exhibitLogExport => 'Export log';

  @override
  String get exhibitLogClear => 'Clear log';

  @override
  String get exhibitLogClearTitle => 'Clear the whole exhibition log?';

  @override
  String get exhibitLogClearBody =>
      'Input and correction records on this device will be deleted. Export them first to keep them.';

  @override
  String get exhibitLogCleared => 'Exhibition log cleared';

  @override
  String get exhibitLogBadge => 'Inputs are being logged to improve the app';

  @override
  String fixSetTime(String time) {
    return 'Set to $time';
  }

  @override
  String fixTimeSet(String time) {
    return 'Set to $time';
  }

  @override
  String rewardNext(int level, String name) {
    return 'Next reward · Lv.$level $name';
  }

  @override
  String get rewardAllOpen => 'All rewards unlocked';

  @override
  String rewardLevelUp(int level) {
    return 'Level $level!';
  }

  @override
  String rewardNewOpened(String names) {
    return 'New: $names';
  }

  @override
  String get rewardSeeAll => 'See rewards';

  @override
  String get rewardOk => 'OK';

  @override
  String get rewardEquip => 'Use';

  @override
  String get rewardEquipped => 'In use';

  @override
  String rewardEquippedToast(String name) {
    return '$name sticker is on';
  }

  @override
  String get rewardApplyTheme => 'Apply theme';

  @override
  String rewardThemeApplied(String name) {
    return '$name theme applied';
  }

  @override
  String get rewardInUse => 'In use';

  @override
  String rewardLockedAt(int level) {
    return 'Unlocks at Lv.$level';
  }

  @override
  String get rewardStickers => 'Stickers';

  @override
  String get rewardStickersSub => 'Your pick sits on the home level card.';

  @override
  String get rewardThemes => 'Theme colors';

  @override
  String get rewardThemesSub =>
      'Changes the whole app\'s color. Also in Settings > Color palette.';

  @override
  String get rewardLevelTable => 'Levels';

  @override
  String rewardLevelRow(int level, int xp) {
    return 'Lv.$level · from $xp XP';
  }

  @override
  String get rewardHowToEarn => 'How to earn XP';

  @override
  String get rewardXpRules => 'Record +5 · Task done +10 · Goal achieved +100';

  @override
  String rewardRecordsStat(int n) {
    return '$n records';
  }

  @override
  String get stickerChick => 'Chick';

  @override
  String get stickerDog => 'Puppy';

  @override
  String get stickerCat => 'Kitten';

  @override
  String get stickerRabbit => 'Bunny';

  @override
  String get stickerBear => 'Bear';

  @override
  String get stickerFox => 'Fox';

  @override
  String get stickerPanda => 'Panda';

  @override
  String get stickerTiger => 'Tiger';

  @override
  String get paletteViolet => 'Violet';

  @override
  String get paletteSky => 'Sky';

  @override
  String get paletteSunset => 'Sunset';

  @override
  String get paletteCherry => 'Cherry';

  @override
  String get paletteInk => 'Ink';

  @override
  String paletteLockedSub(int level) {
    return 'Unlocks at Lv.$level · reward';
  }

  @override
  String get planPrefsTitle => 'Plan conditions';

  @override
  String get planPrefsNone =>
      'Set days and time, and the plan is split to fit them';

  @override
  String get planPrefsEdit => 'Set conditions';

  @override
  String get planPrefsWeekdays => 'Days you can do it';

  @override
  String get planPrefsStart => 'Start date';

  @override
  String get planPrefsStartToday => 'From today';

  @override
  String planPrefsStartFrom(String date) {
    return 'From $date';
  }

  @override
  String get planPrefsMinutes => 'Time you can spend a day';

  @override
  String get planPrefsTimeOfDay => 'Best time of day';

  @override
  String get planPrefsMorning => 'Morning';

  @override
  String get planPrefsAfternoon => 'Afternoon';

  @override
  String get planPrefsEvening => 'Evening';

  @override
  String get planPrefsNight => 'Night';

  @override
  String get planPrefsNote => 'Note (e.g. 2 hours on weekends)';

  @override
  String get planPrefsApply => 'Re-split with these conditions';

  @override
  String get planPrefsClear => 'Clear conditions';

  @override
  String planPrefsDaily(String time) {
    return '$time a day';
  }

  @override
  String planMinutes(int n) {
    return '$n min';
  }

  @override
  String planHours(int n) {
    return '$n h';
  }

  @override
  String get menuButton => 'Menu';

  @override
  String get menuSectionCommon => 'Record and look back';

  @override
  String get menuDiaryDesc => 'Write one line about today and pick a mood';

  @override
  String get menuChatImportDesc =>
      'Find plans and spending in a chat screenshot or pasted chat';

  @override
  String get menuReportDesc =>
      'A summary of last week\'s plans, spending and goals';

  @override
  String get menuSavingAllocDesc =>
      'Choose the order and share for each savings goal';

  @override
  String get menuArchiveDesc => 'See the goals you finished or stopped';

  @override
  String get menuTodayDesc => 'Move the calendar back to today';

  @override
  String get photoButton => 'Record from a photo';

  @override
  String get photoReading => 'Reading the photo…';

  @override
  String get photoReadFailed => 'Couldn\'t read the photo. Please try again.';

  @override
  String get photoNoText => 'No text found in the photo.';

  @override
  String get photoTake => 'Take a photo';

  @override
  String get photoAlbum => 'Choose from album';

  @override
  String get photoFile => 'Choose a photo or chat file';

  @override
  String get photoPasteCapture => 'Paste a copied capture';

  @override
  String gridFolded(int from, int to) {
    return '$from–${to}h · nothing scheduled';
  }

  @override
  String gridFoldAgain(int from, int to) {
    return 'Fold $from–${to}h';
  }

  @override
  String get gridZoomIn => 'Taller hours';

  @override
  String get gridZoomOut => 'Shorter hours';

  @override
  String get guideTitle => 'User guide';

  @override
  String get guideSkip => 'Skip';

  @override
  String get guideNext => 'Next';

  @override
  String get guideStart => 'Get started';

  @override
  String get guideDone => 'Close';

  @override
  String get menuGuideDesc =>
      'See again how to use the box, +, photos and tabs';

  @override
  String get guideP1Title => 'How to use D-AI-LY';

  @override
  String get guideP1I1 => 'One sentence is enough';

  @override
  String get guideP1I1Body =>
      'Write plans, spending, income, goals and alarms the way you\'d say them, and they\'re sorted and saved.';

  @override
  String get guideP1I2 => 'This is a trial version';

  @override
  String get guideP1I2Body =>
      'Records stay only in this browser. Nobody else sees them, and clearing browser data deletes them.';

  @override
  String get guideP1I3 => 'Tell us what you think';

  @override
  String get guideP1I3Body =>
      'Let the person who sent you the link know what felt awkward or what got saved wrong.';

  @override
  String get guideP2Title => 'One sentence in the box below';

  @override
  String get guideP2I1 => 'Plans';

  @override
  String get guideP2I1Body =>
      '\"Dentist tomorrow 3pm\", \"Class every Tue and Thu at 7\"';

  @override
  String get guideP2I2 => 'Money';

  @override
  String get guideP2I2Body => '\"Lunch 4500\", \"Salary 2.5M came in\"';

  @override
  String get guideP2I3 => 'Goals and alarms';

  @override
  String get guideP2I3Body =>
      '\"Read 2 books this month\", \"Wake me at 7 tomorrow\"';

  @override
  String get guideP2I4 => 'Several at once';

  @override
  String get guideP2I4Body =>
      '\"Dinner at Gangnam 7pm, taxi 12000\" is saved as two. Use [Undo] or [Fix] on the line that appears to correct it right away.';

  @override
  String get guideP3Title => 'Add by tapping';

  @override
  String get guideP3I1 => 'The + button';

  @override
  String get guideP3I1Body =>
      'Tap + on the left of the box, pick spending, income, plan, alarm or goal, then tap a category and amount or time.';

  @override
  String get guideP3I2 => 'Matches the tab';

  @override
  String get guideP3I2Body =>
      'It opens as spending in Money, a plan in Calendar and a goal in Goals. Switch with the chips at the top.';

  @override
  String get guideP3I3 => 'By voice';

  @override
  String get guideP3I3Body =>
      'Tap the mic and speak; it\'s saved the same way (when your browser supports it).';

  @override
  String get guideP4Title => 'Photos and chats';

  @override
  String get guideP4I1 => 'Photo button';

  @override
  String get guideP4I1Body =>
      'Pick a receipt, event poster, timetable or chat screenshot with the camera button and it works out what it is.';

  @override
  String get guideP4I2 => 'Photos stay here';

  @override
  String get guideP4I2Body =>
      'Text is read inside this browser and the photo isn\'t sent to the server. The first time takes a few seconds to load the reader.';

  @override
  String get guideP4I3 => 'Paste a chat';

  @override
  String get guideP4I3Body =>
      'Copy a KakaoTalk chat, paste it in the box and send to find agreed plans and split payments.';

  @override
  String get guideP5Title => 'Four tabs';

  @override
  String get guideP5I1 => 'Home';

  @override
  String get guideP5I1Body =>
      'Today\'s plans and tasks, plus your level and rewards. Levels unlock stickers and color themes.';

  @override
  String get guideP5I2 => 'Goals';

  @override
  String get guideP5I2Body =>
      'Make a goal and it\'s split into weekly tasks. Set days and time per day and it fits them.';

  @override
  String get guideP5I3 => 'Calendar';

  @override
  String get guideP5I3Body =>
      'Month, week, 3 days or list. Empty early mornings and nights fold away; pinch or use the zoom buttons to widen hours.';

  @override
  String get guideP5I4 => 'Money';

  @override
  String get guideP5I4Body =>
      'History, calendar, categories and weekly views. Tap income or spending to show only that.';

  @override
  String get guideP6Title => 'Menu and fixing';

  @override
  String get guideP6I1 => 'Menu';

  @override
  String get guideP6I1Body =>
      'The [Menu] at the top left has the one-line diary, weekly review and this guide.';

  @override
  String get guideP6I2 => 'Fix and delete';

  @override
  String get guideP6I2Body =>
      'Tap a record to edit it, swipe to delete. You can also write \"move the dentist to 4pm\".';

  @override
  String get guideP6I3 => 'Alerts, search, settings';

  @override
  String get guideP6I3Body =>
      'The icons at the top right. Change theme and language in Settings.';

  @override
  String coachStepOf(int n, int total) {
    return '$n / $total';
  }

  @override
  String get coachSkip => 'Skip';

  @override
  String get coachNext => 'Next';

  @override
  String get coachPrev => 'Back';

  @override
  String get coachDone => 'Got it';

  @override
  String get coachReplay => 'Show tips again';

  @override
  String get coachReplayDesc =>
      'Walk through the input bar on this screen again';

  @override
  String get introTitle => 'Welcome to D-AI-LY';

  @override
  String get introLead =>
      'Write one sentence the way you\'d say it, and D-AI-LY sorts it into your calendar, budget and goals.';

  @override
  String get introFooter =>
      'Once you\'re in, we\'ll point out each part of the input bar on screen.';

  @override
  String get coachInputTitle => 'Record it in one sentence';

  @override
  String get coachInputBody =>
      'Write events, spending, income, goals or alarms the way you\'d say them and send. Several things in one sentence get split. Tap [Undo] on the bar that appears to cancel right away.';

  @override
  String get coachInputEx1 => 'Dentist tomorrow at 3pm';

  @override
  String get coachInputEx2 => 'Lunch 4500 won, taxi 12000 won';

  @override
  String get coachPasteTitle => 'Paste text from anywhere';

  @override
  String get coachPasteBody =>
      'No need to type. Copy a chat, a card payment text, a note or an email and paste it into the input bar. Paste a whole KakaoTalk chat and it picks out only the plans you agreed on and the money to split.';

  @override
  String get coachPlusTitle => '+ Quick entry';

  @override
  String get coachPlusBody =>
      'When typing is a hassle, tap +. Pick a category and tap amount or time buttons. It opens as spending, event or goal to match this tab; switch with the chips on top.';

  @override
  String get coachPhotoTitle => 'Record from a photo';

  @override
  String get coachPhotoBody =>
      'Pick a receipt, a timetable or event poster, or a chat screenshot, and it works out what it is and reads it. Text is read on your device; the photo is never sent to the server. The first time takes a few seconds longer.';

  @override
  String get coachMicTitle => 'Record by voice';

  @override
  String get coachMicBody =>
      'Tap the mic and speak; it writes it down and sends when you stop talking. Tap again while listening to stop. Works in browsers with speech recognition, such as Chrome.';

  @override
  String get coachGoalsInputTitle => 'Goals in one sentence too';

  @override
  String get coachGoalsInputBody =>
      'Write a goal and it first asks for the start date, deadline, daily time and weekdays, then splits it into weekly tasks to match. Pick and edit the tasks, then tap [Confirm] to create the goal.';

  @override
  String get coachGoalsInputEx1 => 'TOEIC 900 in 3 months';

  @override
  String get coachGoalsInputEx2 => 'Read 2 books this month';

  @override
  String get coachGoalsPlusTitle => 'Make a goal with +';

  @override
  String get coachGoalsPlusBody =>
      'On this tab, + opens goal creation. Pick a type such as exam, exercise or saving, then tap a period and frequency to make a plan.';

  @override
  String get coachCalInputTitle => 'Events with a date and time';

  @override
  String get coachCalInputBody =>
      'Write the date and time together and it goes into your calendar. Weekly repeating events take one sentence too.';

  @override
  String get coachCalInputEx1 => 'Dinner at Gangnam Friday 7pm';

  @override
  String get coachCalInputEx2 => 'Class every Tue and Thu at 7';

  @override
  String get coachCalPhotoTitle => 'Timetable or poster photo';

  @override
  String get coachCalPhotoBody =>
      'Pick a class timetable or event poster and it reads the events and shows a preview. Save only the ones you want.';

  @override
  String get coachMoneyPlusTitle => 'A budget you just tap';

  @override
  String get coachMoneyPlusBody =>
      'Tap + to log spending. Pick a spending category and set the amount with the buttons.';

  @override
  String get coachMoneyPhotoTitle => 'Receipt photo';

  @override
  String get coachMoneyPhotoBody =>
      'Pick a receipt photo and it reads the shop, amount and date into your spending. For card payment texts, copy and paste them into the input bar.';

  @override
  String get coachHeroTitle => 'Today at a glance, and your mood';

  @override
  String get coachHeroBody =>
      'Under the greeting you see today\'s events and how many goals are in progress. Habit streaks and overdue tasks show up here too. Tap the dotted circle on the right to log today\'s mood with an emoji, and open [Trend] to see how it changes.';

  @override
  String get coachLevelTitle => 'Level and XP';

  @override
  String get coachLevelBody =>
      'Each event, expense or income you record earns 5 XP, finishing a task 10 XP, and reaching a goal 100 XP. Your first level-up takes 10 records. Even levels unlock animal stickers and odd levels unlock new theme colors. Tap the card to see rewards, wear a sticker or change the theme.';

  @override
  String get coachCalViewTitle => 'Month, week, 3 days or list';

  @override
  String get coachCalViewBody =>
      'Switch views with the buttons on top. Month shows each day\'s event titles, week and 3 days show a timetable, and list shows events by date. Events are colored by category such as work or plans; change the colors in Menu > Event categories and colors. In the timetable, empty early and late hours fold away; pinch or use the magnifier buttons to widen the hours.';

  @override
  String get coachMoneyViewTitle => 'List, calendar, category or weekly';

  @override
  String get coachMoneyViewBody =>
      'Switch views with the buttons on top. List shows records by date, calendar shows money out and in for each day, category shows where you spent (tap one to see just those), and weekly shows each week\'s spending and top category.';

  @override
  String get coachMoneyFilterTitle => 'Show only income or spending';

  @override
  String get coachMoneyFilterBody =>
      'Tap the income or spending tile to show only that. Tap again to see everything. Use the arrows at the top to see last month.';

  @override
  String planHoursMinutes(int h, int m) {
    return '${h}h ${m}m';
  }

  @override
  String get planCondPeriod => 'Period';

  @override
  String get planCondNoEnd => 'No deadline';

  @override
  String planCondEndOn(String date) {
    return 'until $date';
  }

  @override
  String planCondWeeks(int n) {
    return '$n wk';
  }

  @override
  String get planCondUnset => 'Not set';

  @override
  String get planCondMinus30 => '−30m';

  @override
  String get planCondPlus30 => '+30m';

  @override
  String get planCondPlus1h => '+1h';

  @override
  String get planCondReset => 'Reset';

  @override
  String planCondLead(String title) {
    return 'Before splitting \'$title\' into tasks, tell us the period and the time you have.';
  }

  @override
  String get planCondMake => 'Split tasks with these';

  @override
  String get planCondSkip => 'Skip';

  @override
  String get evTeachTitle => 'Read it wrong? Tell us';

  @override
  String get evTeachBody =>
      'We\'ll remember what you say and use it from your next input. If something in this record needs fixing, we\'ll fix it too.';

  @override
  String get evTeachHint =>
      'e.g. The dentist was at 10am · I work out at 7pm on weekdays';

  @override
  String get evTeachSend => 'Tell';

  @override
  String get evTeachSaved =>
      'Got it. We\'ll read it this way from your next input.';

  @override
  String evTeachMemory(int n) {
    return 'Remembering $n';
  }

  @override
  String get evTeachForget => 'Forget';

  @override
  String get catAuto => 'Auto';

  @override
  String catAutoAs(String name) {
    return 'Auto · $name';
  }

  @override
  String get catNone => 'No category';

  @override
  String get catEdit => 'Edit categories and colors';

  @override
  String get catTitle => 'Event categories and colors';

  @override
  String get catLead =>
      'Give each category a color and the calendar shows events in it. Events without a category are guessed from the title (meeting→Work, plans→Plans, class→Study, gym or doctor→Health).';

  @override
  String get catPickColor => 'Pick a color';

  @override
  String get catDelete => 'Delete category';

  @override
  String get catNewHint => 'New category name (e.g. Club)';

  @override
  String get catAdd => 'Add';

  @override
  String get catFull => 'Up to 10 categories';

  @override
  String get menuCatDesc =>
      'Split events into work, plans and more, each in its own color';

  @override
  String calMoreEvents(int n) {
    return '+$n';
  }

  @override
  String get catWork => 'Work';

  @override
  String get catSocial => 'Plans';

  @override
  String get catStudy => 'Study';

  @override
  String get catHealth => 'Health';

  @override
  String get catPersonal => 'Personal';

  @override
  String evSrcUserNote(String note) {
    return 'Set from what you told us: ‘$note’';
  }

  @override
  String evNoteFromUser(String note, String time) {
    return 'Set the time to $time from what you told us: ‘$note’';
  }

  @override
  String get calWeekCopyShort => 'Last week';

  @override
  String evSrcPartOfDay(String phrase) {
    return 'Default time for “$phrase” (dawn 5, morning 8, lunch 12, evening 6, night 9)';
  }

  @override
  String evNotePartOfDay(String word, String time) {
    return 'Only “$word” was given, so the default time $time was used';
  }

  @override
  String get fixAllDay => 'Make all day';

  @override
  String get fixAllDayDone => 'Changed to all day';
}

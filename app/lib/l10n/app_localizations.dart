import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ko.dart';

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
    Locale('ko'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In ko, this message translates to:
  /// **'D-AI-LY'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In ko, this message translates to:
  /// **'홈'**
  String get navHome;

  /// No description provided for @navGoals.
  ///
  /// In ko, this message translates to:
  /// **'목표'**
  String get navGoals;

  /// No description provided for @navCalendar.
  ///
  /// In ko, this message translates to:
  /// **'캘린더'**
  String get navCalendar;

  /// No description provided for @navExpenses.
  ///
  /// In ko, this message translates to:
  /// **'가계부'**
  String get navExpenses;

  /// No description provided for @onbSkip.
  ///
  /// In ko, this message translates to:
  /// **'건너뛰기'**
  String get onbSkip;

  /// No description provided for @onbNext.
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get onbNext;

  /// No description provided for @onbStart.
  ///
  /// In ko, this message translates to:
  /// **'시작하기'**
  String get onbStart;

  /// No description provided for @onbTitle1.
  ///
  /// In ko, this message translates to:
  /// **'한 문장이면 끝'**
  String get onbTitle1;

  /// No description provided for @onbBody1.
  ///
  /// In ko, this message translates to:
  /// **'일정·가계부·목표를 자연어 한 줄로 입력하세요.'**
  String get onbBody1;

  /// No description provided for @onbTitle2.
  ///
  /// In ko, this message translates to:
  /// **'목표는 코치가 분해'**
  String get onbTitle2;

  /// No description provided for @onbBody2.
  ///
  /// In ko, this message translates to:
  /// **'목표를 주차별 태스크로 나누고 진행을 추적해요.'**
  String get onbBody2;

  /// No description provided for @onbTitle3.
  ///
  /// In ko, this message translates to:
  /// **'놓치면 살짝 넛지'**
  String get onbTitle3;

  /// No description provided for @onbBody3.
  ///
  /// In ko, this message translates to:
  /// **'이탈을 감지해 부드럽게 다시 시작하도록 도와요.'**
  String get onbBody3;

  /// No description provided for @onbTitle4.
  ///
  /// In ko, this message translates to:
  /// **'내 데이터는 내 기기에'**
  String get onbTitle4;

  /// No description provided for @onbBody4.
  ///
  /// In ko, this message translates to:
  /// **'개인 정보는 기기 안에만 저장하고 PII는 마스킹해요.'**
  String get onbBody4;

  /// No description provided for @setTitle.
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get setTitle;

  /// No description provided for @setTheme.
  ///
  /// In ko, this message translates to:
  /// **'테마'**
  String get setTheme;

  /// No description provided for @themeLight.
  ///
  /// In ko, this message translates to:
  /// **'라이트'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In ko, this message translates to:
  /// **'다크'**
  String get themeDark;

  /// No description provided for @themeAuto.
  ///
  /// In ko, this message translates to:
  /// **'시간 자동'**
  String get themeAuto;

  /// No description provided for @setReplayOnboarding.
  ///
  /// In ko, this message translates to:
  /// **'온보딩 다시 보기'**
  String get setReplayOnboarding;

  /// No description provided for @setReplayOnboardingSub.
  ///
  /// In ko, this message translates to:
  /// **'다음 실행 시 소개 화면을 표시합니다.'**
  String get setReplayOnboardingSub;

  /// No description provided for @setReplayOnboardingDone.
  ///
  /// In ko, this message translates to:
  /// **'다음 실행 시 온보딩이 표시됩니다.'**
  String get setReplayOnboardingDone;

  /// No description provided for @setExport.
  ///
  /// In ko, this message translates to:
  /// **'데이터 내보내기'**
  String get setExport;

  /// No description provided for @setExportSub.
  ///
  /// In ko, this message translates to:
  /// **'전체 데이터를 백업 파일로 저장'**
  String get setExportSub;

  /// No description provided for @setExportDone.
  ///
  /// In ko, this message translates to:
  /// **'백업 저장: {path}'**
  String setExportDone(String path);

  /// No description provided for @setImport.
  ///
  /// In ko, this message translates to:
  /// **'데이터 가져오기'**
  String get setImport;

  /// No description provided for @setImportSub.
  ///
  /// In ko, this message translates to:
  /// **'백업 파일로 복원(기존 데이터 대체)'**
  String get setImportSub;

  /// No description provided for @setImportConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'데이터 가져오기'**
  String get setImportConfirmTitle;

  /// No description provided for @setImportConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'현재 데이터를 백업 파일 내용으로 대체합니다. 계속할까요?'**
  String get setImportConfirmBody;

  /// No description provided for @setImportDone.
  ///
  /// In ko, this message translates to:
  /// **'복원 완료. 앱을 다시 시작해 주세요.'**
  String get setImportDone;

  /// No description provided for @setImportMissing.
  ///
  /// In ko, this message translates to:
  /// **'백업 파일이 없어요.'**
  String get setImportMissing;

  /// No description provided for @commonCancel.
  ///
  /// In ko, this message translates to:
  /// **'취소'**
  String get commonCancel;

  /// No description provided for @commonRestore.
  ///
  /// In ko, this message translates to:
  /// **'복원'**
  String get commonRestore;

  /// No description provided for @setBackend.
  ///
  /// In ko, this message translates to:
  /// **'백엔드 주소'**
  String get setBackend;

  /// No description provided for @setVersion.
  ///
  /// In ko, this message translates to:
  /// **'버전'**
  String get setVersion;

  /// No description provided for @greetDawn.
  ///
  /// In ko, this message translates to:
  /// **'고요한 새벽이에요'**
  String get greetDawn;

  /// No description provided for @greetMorning.
  ///
  /// In ko, this message translates to:
  /// **'좋은 아침이에요'**
  String get greetMorning;

  /// No description provided for @greetAfternoon.
  ///
  /// In ko, this message translates to:
  /// **'활기찬 오후예요'**
  String get greetAfternoon;

  /// No description provided for @greetEvening.
  ///
  /// In ko, this message translates to:
  /// **'편안한 저녁이에요'**
  String get greetEvening;

  /// No description provided for @chipTodayEvents.
  ///
  /// In ko, this message translates to:
  /// **'오늘 일정 {n}'**
  String chipTodayEvents(int n);

  /// No description provided for @chipActiveGoals.
  ///
  /// In ko, this message translates to:
  /// **'진행 목표 {n}'**
  String chipActiveGoals(int n);

  /// No description provided for @chipOverdue.
  ///
  /// In ko, this message translates to:
  /// **'밀림 {n}'**
  String chipOverdue(int n);

  /// No description provided for @homeGoalsSection.
  ///
  /// In ko, this message translates to:
  /// **'진행 중인 목표'**
  String get homeGoalsSection;

  /// No description provided for @homeEmpty.
  ///
  /// In ko, this message translates to:
  /// **'아래 입력창에 자연어로 일정·가계부·목표를 입력해 보세요.'**
  String get homeEmpty;

  /// No description provided for @inputHint.
  ///
  /// In ko, this message translates to:
  /// **'무엇이든 자연어로 입력해보세요'**
  String get inputHint;

  /// No description provided for @moodDialogTitle.
  ///
  /// In ko, this message translates to:
  /// **'오늘 기분은 어때요?'**
  String get moodDialogTitle;

  /// No description provided for @moodTrend.
  ///
  /// In ko, this message translates to:
  /// **'추이 보기'**
  String get moodTrend;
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
      <String>['en', 'ko'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ko':
      return AppLocalizationsKo();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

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
  /// **'놓치면 살짝 알림'**
  String get onbTitle3;

  /// No description provided for @onbBody3.
  ///
  /// In ko, this message translates to:
  /// **'목표를 한동안 미뤄 두면 코치가 알아채고 부드럽게 다시 시작하도록 도와요.'**
  String get onbBody3;

  /// No description provided for @onbTitle4.
  ///
  /// In ko, this message translates to:
  /// **'내 데이터는 내 기기에'**
  String get onbTitle4;

  /// No description provided for @onbBody4.
  ///
  /// In ko, this message translates to:
  /// **'기록은 이 기기 안에만 저장하고, AI가 읽기 전에 이름·전화번호 같은 개인 정보를 가려요.'**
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

  /// No description provided for @setPalette.
  ///
  /// In ko, this message translates to:
  /// **'테마 색'**
  String get setPalette;

  /// No description provided for @paletteClassic.
  ///
  /// In ko, this message translates to:
  /// **'기본'**
  String get paletteClassic;

  /// No description provided for @paletteCoral.
  ///
  /// In ko, this message translates to:
  /// **'코랄·모카'**
  String get paletteCoral;

  /// No description provided for @setReplayOnboarding.
  ///
  /// In ko, this message translates to:
  /// **'온보딩 다시 보기'**
  String get setReplayOnboarding;

  /// No description provided for @setReplayOnboardingSub.
  ///
  /// In ko, this message translates to:
  /// **'다음에 앱을 열 때 소개 화면을 다시 보여 줘요'**
  String get setReplayOnboardingSub;

  /// No description provided for @setReplayOnboardingDone.
  ///
  /// In ko, this message translates to:
  /// **'다음에 앱을 열면 소개 화면이 나와요.'**
  String get setReplayOnboardingDone;

  /// No description provided for @setAlarms.
  ///
  /// In ko, this message translates to:
  /// **'맞춘 알람'**
  String get setAlarms;

  /// No description provided for @setAlarmsSub.
  ///
  /// In ko, this message translates to:
  /// **'맞춘 알람을 보고 고치거나 끌 수 있어요'**
  String get setAlarmsSub;

  /// No description provided for @setMorningBrief.
  ///
  /// In ko, this message translates to:
  /// **'아침 브리핑'**
  String get setMorningBrief;

  /// No description provided for @setMorningBriefSub.
  ///
  /// In ko, this message translates to:
  /// **'오늘 일정·할 일·예산을 아침에 한 줄로 알려 줘요'**
  String get setMorningBriefSub;

  /// No description provided for @setEveningPrompt.
  ///
  /// In ko, this message translates to:
  /// **'저녁 한 줄 기록'**
  String get setEveningPrompt;

  /// No description provided for @setEveningPromptSub.
  ///
  /// In ko, this message translates to:
  /// **'저녁에 오늘 쓴 돈이나 한 일을 물어요. 알림에서 바로 답할 수 있어요'**
  String get setEveningPromptSub;

  /// No description provided for @setBriefTime.
  ///
  /// In ko, this message translates to:
  /// **'알림 시각'**
  String get setBriefTime;

  /// No description provided for @setPaymentCapture.
  ///
  /// In ko, this message translates to:
  /// **'결제 알림으로 자동 기록'**
  String get setPaymentCapture;

  /// No description provided for @setPaymentCaptureSub.
  ///
  /// In ko, this message translates to:
  /// **'카드·페이 앱의 결제 알림에서 금액과 가게를 읽어 가계부에 적어요. 알림 글은 저장하지 않고 기기 밖으로 보내지 않아요'**
  String get setPaymentCaptureSub;

  /// No description provided for @setPaymentCaptureOn.
  ///
  /// In ko, this message translates to:
  /// **'결제 알림을 읽어 가계부에 적고 있어요'**
  String get setPaymentCaptureOn;

  /// No description provided for @setPaymentCaptureNeedsAccess.
  ///
  /// In ko, this message translates to:
  /// **'알림 접근을 허용해야 기록을 시작해요'**
  String get setPaymentCaptureNeedsAccess;

  /// No description provided for @setPaymentCaptureAllow.
  ///
  /// In ko, this message translates to:
  /// **'알림 접근 허용하기'**
  String get setPaymentCaptureAllow;

  /// No description provided for @setPaymentCaptureAllowSub.
  ///
  /// In ko, this message translates to:
  /// **'시스템 설정에서 D-AI-LY 를 켜고 돌아오세요'**
  String get setPaymentCaptureAllowSub;

  /// No description provided for @setDeviceCal.
  ///
  /// In ko, this message translates to:
  /// **'기기 캘린더'**
  String get setDeviceCal;

  /// No description provided for @setDeviceCalShow.
  ///
  /// In ko, this message translates to:
  /// **'기기 캘린더 일정 보기'**
  String get setDeviceCalShow;

  /// No description provided for @setDeviceCalShowSub.
  ///
  /// In ko, this message translates to:
  /// **'휴대폰 캘린더의 일정을 함께 보여 줘요. 읽기만 하고 앱에는 저장하지 않아요'**
  String get setDeviceCalShowSub;

  /// No description provided for @setDeviceCalNone.
  ///
  /// In ko, this message translates to:
  /// **'기기에 캘린더가 없어요'**
  String get setDeviceCalNone;

  /// No description provided for @setDeviceCalMirror.
  ///
  /// In ko, this message translates to:
  /// **'D-AI-LY 일정을 기기 캘린더에도 쓰기'**
  String get setDeviceCalMirror;

  /// No description provided for @setDeviceCalMirrorSub.
  ///
  /// In ko, this message translates to:
  /// **'켠 뒤 새로 저장한 일정부터 기기 캘린더에도 적어요. 이미 있던 일정은 옮기지 않아요'**
  String get setDeviceCalMirrorSub;

  /// No description provided for @setDeviceCalTarget.
  ///
  /// In ko, this message translates to:
  /// **'쓸 캘린더'**
  String get setDeviceCalTarget;

  /// No description provided for @setDeviceCalTargetNote.
  ///
  /// In ko, this message translates to:
  /// **'구글·iCloud 같은 계정 캘린더를 고르면 그 계정으로도 동기화돼요'**
  String get setDeviceCalTargetNote;

  /// No description provided for @setDeviceCalNoWritable.
  ///
  /// In ko, this message translates to:
  /// **'쓸 수 있는 기기 캘린더가 없어요'**
  String get setDeviceCalNoWritable;

  /// No description provided for @setDeviceCalDenied.
  ///
  /// In ko, this message translates to:
  /// **'캘린더 접근을 허용하지 않아 기기 캘린더를 쓸 수 없어요. 다시 시도하거나 기기 설정에서 D-AI-LY 의 캘린더 접근을 켜 주세요.'**
  String get setDeviceCalDenied;

  /// No description provided for @setDeviceCalRetry.
  ///
  /// In ko, this message translates to:
  /// **'다시 시도'**
  String get setDeviceCalRetry;

  /// No description provided for @setExport.
  ///
  /// In ko, this message translates to:
  /// **'데이터 내보내기'**
  String get setExport;

  /// No description provided for @setExportSub.
  ///
  /// In ko, this message translates to:
  /// **'모든 데이터를 백업 파일로 저장해요'**
  String get setExportSub;

  /// No description provided for @setExportDone.
  ///
  /// In ko, this message translates to:
  /// **'백업을 저장했어요: {path}'**
  String setExportDone(String path);

  /// No description provided for @setImport.
  ///
  /// In ko, this message translates to:
  /// **'데이터 가져오기'**
  String get setImport;

  /// No description provided for @setImportSub.
  ///
  /// In ko, this message translates to:
  /// **'백업 파일로 복원해요. 지금 데이터는 파일 내용으로 바뀌어요'**
  String get setImportSub;

  /// No description provided for @setImportConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'데이터 가져오기'**
  String get setImportConfirmTitle;

  /// No description provided for @setImportConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'지금 데이터를 백업 파일 내용으로 바꿔요. 계속할까요?'**
  String get setImportConfirmBody;

  /// No description provided for @setImportDone.
  ///
  /// In ko, this message translates to:
  /// **'복원했어요.'**
  String get setImportDone;

  /// No description provided for @setImportMissing.
  ///
  /// In ko, this message translates to:
  /// **'백업 파일이 없어요.'**
  String get setImportMissing;

  /// No description provided for @setExportSubEncrypted.
  ///
  /// In ko, this message translates to:
  /// **'모든 데이터를 암호화한 백업 파일로 저장해요'**
  String get setExportSubEncrypted;

  /// No description provided for @backupPassTitle.
  ///
  /// In ko, this message translates to:
  /// **'백업 비밀번호'**
  String get backupPassTitle;

  /// No description provided for @backupPassOn.
  ///
  /// In ko, this message translates to:
  /// **'설정했어요 · 내보내는 파일을 암호화해요'**
  String get backupPassOn;

  /// No description provided for @backupPassOff.
  ///
  /// In ko, this message translates to:
  /// **'설정하지 않았어요 · 내보내는 파일을 암호화하지 않아요'**
  String get backupPassOff;

  /// No description provided for @backupPassSetTitle.
  ///
  /// In ko, this message translates to:
  /// **'백업 비밀번호 설정'**
  String get backupPassSetTitle;

  /// No description provided for @backupPassNew.
  ///
  /// In ko, this message translates to:
  /// **'새 비밀번호'**
  String get backupPassNew;

  /// No description provided for @backupPassConfirmField.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호 확인'**
  String get backupPassConfirmField;

  /// No description provided for @backupPassTooShort.
  ///
  /// In ko, this message translates to:
  /// **'4자 이상 입력해 주세요.'**
  String get backupPassTooShort;

  /// No description provided for @backupPassMismatch.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호가 일치하지 않아요.'**
  String get backupPassMismatch;

  /// No description provided for @backupPassEnterTitle.
  ///
  /// In ko, this message translates to:
  /// **'백업 비밀번호 입력'**
  String get backupPassEnterTitle;

  /// No description provided for @backupPassField.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호'**
  String get backupPassField;

  /// No description provided for @backupPassWrong.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호가 올바르지 않아요.'**
  String get backupPassWrong;

  /// No description provided for @backupPassChange.
  ///
  /// In ko, this message translates to:
  /// **'변경'**
  String get backupPassChange;

  /// No description provided for @backupPassClear.
  ///
  /// In ko, this message translates to:
  /// **'해제'**
  String get backupPassClear;

  /// No description provided for @backupPassClearConfirm.
  ///
  /// In ko, this message translates to:
  /// **'백업 비밀번호를 해제할까요? 이후 내보내기는 암호화되지 않아요.'**
  String get backupPassClearConfirm;

  /// No description provided for @backupPassSaved.
  ///
  /// In ko, this message translates to:
  /// **'백업 비밀번호를 설정했어요.'**
  String get backupPassSaved;

  /// No description provided for @backupPassCleared.
  ///
  /// In ko, this message translates to:
  /// **'백업 비밀번호를 해제했어요.'**
  String get backupPassCleared;

  /// No description provided for @backupAutoTitle.
  ///
  /// In ko, this message translates to:
  /// **'자동 백업'**
  String get backupAutoTitle;

  /// No description provided for @backupAutoSub.
  ///
  /// In ko, this message translates to:
  /// **'매일 자동으로 저장하고 최근 7개를 이 기기에 보관해요 · 비밀번호와 상관없이 암호화하지 않아요'**
  String get backupAutoSub;

  /// No description provided for @commonCancel.
  ///
  /// In ko, this message translates to:
  /// **'취소'**
  String get commonCancel;

  /// No description provided for @setDiagnostics.
  ///
  /// In ko, this message translates to:
  /// **'진단 로그'**
  String get setDiagnostics;

  /// No description provided for @setDiagnosticsSub.
  ///
  /// In ko, this message translates to:
  /// **'이 기기에 쌓인 오류 기록이에요. 저절로 보내지 않아요'**
  String get setDiagnosticsSub;

  /// No description provided for @setDiagnosticsShare.
  ///
  /// In ko, this message translates to:
  /// **'내보내기'**
  String get setDiagnosticsShare;

  /// No description provided for @setDiagnosticsClear.
  ///
  /// In ko, this message translates to:
  /// **'지우기'**
  String get setDiagnosticsClear;

  /// No description provided for @setDiagnosticsEmpty.
  ///
  /// In ko, this message translates to:
  /// **'기록된 오류가 없어요.\n문제가 생기면 여기에 남아요.'**
  String get setDiagnosticsEmpty;

  /// No description provided for @draftBadge.
  ///
  /// In ko, this message translates to:
  /// **'초안'**
  String get draftBadge;

  /// No description provided for @setDraftPreview.
  ///
  /// In ko, this message translates to:
  /// **'온디바이스 선행 초안'**
  String get setDraftPreview;

  /// No description provided for @setDraftPreviewSub.
  ///
  /// In ko, this message translates to:
  /// **'보내자마자 기기 모델이 먼저 읽어 초안을 보여 줘요. 저장은 서버 응답으로 해요'**
  String get setDraftPreviewSub;

  /// No description provided for @setInputSuggestions.
  ///
  /// In ko, this message translates to:
  /// **'최근 입력 제안'**
  String get setInputSuggestions;

  /// No description provided for @setInputSuggestionsSub.
  ///
  /// In ko, this message translates to:
  /// **'입력창을 누르면 자주 쓰는 입력을 칩으로 보여 줘요. 기기 기록으로만 계산해요'**
  String get setInputSuggestionsSub;

  /// No description provided for @setClipboardSuggest.
  ///
  /// In ko, this message translates to:
  /// **'복사한 문장 제안'**
  String get setClipboardSuggest;

  /// No description provided for @setClipboardSuggestSub.
  ///
  /// In ko, this message translates to:
  /// **'앱으로 돌아오거나 입력창을 누를 때 복사해 둔 일정·지출 문장을 넣을지 물어요. 복사한 문장은 저장하지 않아요'**
  String get setClipboardSuggestSub;

  /// No description provided for @learnInputSuggestionsDesc.
  ///
  /// In ko, this message translates to:
  /// **'입력창에서 저장한 문장을 모아 자주 쓰는 것부터 칩으로 다시 보여 줘요. 설정의 최근 입력 제안과 같은 스위치예요'**
  String get learnInputSuggestionsDesc;

  /// No description provided for @learnInputSuggestionsFact.
  ///
  /// In ko, this message translates to:
  /// **'\'{text}\' · {count}번 썼어요'**
  String learnInputSuggestionsFact(String text, int count);

  /// No description provided for @a11ySend.
  ///
  /// In ko, this message translates to:
  /// **'보내기'**
  String get a11ySend;

  /// No description provided for @a11yPrevMonth.
  ///
  /// In ko, this message translates to:
  /// **'이전 달'**
  String get a11yPrevMonth;

  /// No description provided for @a11yNextMonth.
  ///
  /// In ko, this message translates to:
  /// **'다음 달'**
  String get a11yNextMonth;

  /// No description provided for @a11yPickMonth.
  ///
  /// In ko, this message translates to:
  /// **'연·월 선택'**
  String get a11yPickMonth;

  /// No description provided for @a11yDecreaseWeeks.
  ///
  /// In ko, this message translates to:
  /// **'기간 1주 줄이기'**
  String get a11yDecreaseWeeks;

  /// No description provided for @a11yIncreaseWeeks.
  ///
  /// In ko, this message translates to:
  /// **'기간 1주 늘리기'**
  String get a11yIncreaseWeeks;

  /// No description provided for @a11yDeleteTask.
  ///
  /// In ko, this message translates to:
  /// **'태스크 삭제'**
  String get a11yDeleteTask;

  /// No description provided for @a11yDeleteSubGoal.
  ///
  /// In ko, this message translates to:
  /// **'하위 목표 삭제'**
  String get a11yDeleteSubGoal;

  /// No description provided for @a11yDeleteModel.
  ///
  /// In ko, this message translates to:
  /// **'오프라인 모델 삭제'**
  String get a11yDeleteModel;

  /// No description provided for @acctSection.
  ///
  /// In ko, this message translates to:
  /// **'계정'**
  String get acctSection;

  /// No description provided for @acctSignedOut.
  ///
  /// In ko, this message translates to:
  /// **'로그인하지 않았어요'**
  String get acctSignedOut;

  /// No description provided for @acctGoogle.
  ///
  /// In ko, this message translates to:
  /// **'Google로 로그인'**
  String get acctGoogle;

  /// No description provided for @acctApple.
  ///
  /// In ko, this message translates to:
  /// **'Apple로 로그인'**
  String get acctApple;

  /// No description provided for @acctSignOut.
  ///
  /// In ko, this message translates to:
  /// **'로그아웃'**
  String get acctSignOut;

  /// No description provided for @acctLinkedNote.
  ///
  /// In ko, this message translates to:
  /// **'로그아웃해도 이 기기는 계정에 연결된 채 남아요(서버 사용량 집계용). 계정을 삭제하면 연결도 지워져요.'**
  String get acctLinkedNote;

  /// No description provided for @setInsightsSync.
  ///
  /// In ko, this message translates to:
  /// **'상호작용 기록 서버 동기화'**
  String get setInsightsSync;

  /// No description provided for @setInsightsSyncSub.
  ///
  /// In ko, this message translates to:
  /// **'켠 뒤의 기록만 감정·주제·기능 이름으로 보내요. 입력 문장·금액·제목은 보내지 않고, 끄면 서버 사본을 지워요'**
  String get setInsightsSyncSub;

  /// No description provided for @acctDelete.
  ///
  /// In ko, this message translates to:
  /// **'계정 삭제'**
  String get acctDelete;

  /// No description provided for @acctDeleteConfirm.
  ///
  /// In ko, this message translates to:
  /// **'서버의 계정 정보(요금제·연결)와 인사이트 동기화 사본을 지우고 로그아웃해요. 이 기기의 일정·가계부 데이터는 지워지지 않아요. 계속할까요?'**
  String get acctDeleteConfirm;

  /// No description provided for @acctDeleteDone.
  ///
  /// In ko, this message translates to:
  /// **'계정을 삭제했어요.'**
  String get acctDeleteDone;

  /// No description provided for @acctSignInFail.
  ///
  /// In ko, this message translates to:
  /// **'로그인에 실패했어요. 잠시 후 다시 시도해 주세요.'**
  String get acctSignInFail;

  /// No description provided for @acctWhySignIn.
  ///
  /// In ko, this message translates to:
  /// **'모든 기능은 로그인 없이 쓸 수 있어요. 로그인하면 나중에 나올 프리미엄 기능과 기기 간 동기화를 쓸 수 있고, 개인 데이터는 지금처럼 이 기기 안에만 저장돼요.'**
  String get acctWhySignIn;

  /// No description provided for @setBackend.
  ///
  /// In ko, this message translates to:
  /// **'백엔드 주소'**
  String get setBackend;

  /// No description provided for @setDemoSeed.
  ///
  /// In ko, this message translates to:
  /// **'시연용 데이터'**
  String get setDemoSeed;

  /// No description provided for @setDemoSeedSub.
  ///
  /// In ko, this message translates to:
  /// **'시연 준비용으로 일정·지출·목표·기분 한 달 치를 넣거나 지워요'**
  String get setDemoSeedSub;

  /// No description provided for @setDemoSeedSubSeeded.
  ///
  /// In ko, this message translates to:
  /// **'시연용 데이터가 들어 있어요'**
  String get setDemoSeedSubSeeded;

  /// No description provided for @setDemoSeedPrompt.
  ///
  /// In ko, this message translates to:
  /// **'이미 있는 시연용 데이터는 지우고 다시 넣어요. 직접 입력한 기록은 그대로 둬요.'**
  String get setDemoSeedPrompt;

  /// No description provided for @setDemoSeedInsert.
  ///
  /// In ko, this message translates to:
  /// **'넣기'**
  String get setDemoSeedInsert;

  /// No description provided for @setDemoSeedClear.
  ///
  /// In ko, this message translates to:
  /// **'지우기'**
  String get setDemoSeedClear;

  /// No description provided for @setDemoSeedDone.
  ///
  /// In ko, this message translates to:
  /// **'시연용 데이터 {n}건을 넣었어요'**
  String setDemoSeedDone(int n);

  /// No description provided for @setDemoSeedCleared.
  ///
  /// In ko, this message translates to:
  /// **'시연용 데이터를 지웠어요'**
  String get setDemoSeedCleared;

  /// No description provided for @usabilityMode.
  ///
  /// In ko, this message translates to:
  /// **'사용성 측정'**
  String get usabilityMode;

  /// No description provided for @usabilityModeSub.
  ///
  /// In ko, this message translates to:
  /// **'전시 부스용이에요. 과제마다 누른 횟수와 걸린 시간을 재고, 기록은 이 기기에만 남아요'**
  String get usabilityModeSub;

  /// No description provided for @usabilityResults.
  ///
  /// In ko, this message translates to:
  /// **'측정 결과'**
  String get usabilityResults;

  /// No description provided for @usabilityResultsSub.
  ///
  /// In ko, this message translates to:
  /// **'참가자·과제별 기록과 입력 방식별 평균을 보고 CSV로 내보내요'**
  String get usabilityResultsSub;

  /// No description provided for @usabilityPanelOpen.
  ///
  /// In ko, this message translates to:
  /// **'측정 패널 열기'**
  String get usabilityPanelOpen;

  /// No description provided for @usabilityPanelClose.
  ///
  /// In ko, this message translates to:
  /// **'측정 패널 접기'**
  String get usabilityPanelClose;

  /// No description provided for @usabilityParticipant.
  ///
  /// In ko, this message translates to:
  /// **'참가자'**
  String get usabilityParticipant;

  /// No description provided for @usabilityNextParticipant.
  ///
  /// In ko, this message translates to:
  /// **'다음 참가자'**
  String get usabilityNextParticipant;

  /// No description provided for @usabilityEnterParticipant.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get usabilityEnterParticipant;

  /// No description provided for @usabilityParticipantHint.
  ///
  /// In ko, this message translates to:
  /// **'예: P6'**
  String get usabilityParticipantHint;

  /// No description provided for @usabilityParticipantNeeded.
  ///
  /// In ko, this message translates to:
  /// **'참가자를 먼저 고르세요'**
  String get usabilityParticipantNeeded;

  /// No description provided for @usabilityTask.
  ///
  /// In ko, this message translates to:
  /// **'과제'**
  String get usabilityTask;

  /// No description provided for @usabilityStart.
  ///
  /// In ko, this message translates to:
  /// **'시작'**
  String get usabilityStart;

  /// No description provided for @usabilityStop.
  ///
  /// In ko, this message translates to:
  /// **'끝내기'**
  String get usabilityStop;

  /// No description provided for @usabilitySkip.
  ///
  /// In ko, this message translates to:
  /// **'건너뛰기'**
  String get usabilitySkip;

  /// No description provided for @usabilityLive.
  ///
  /// In ko, this message translates to:
  /// **'{taps}탭 · {seconds}초'**
  String usabilityLive(int taps, int seconds);

  /// No description provided for @usabilityAttemptLine.
  ///
  /// In ko, this message translates to:
  /// **'{method} · {taps}탭 · {seconds}초'**
  String usabilityAttemptLine(String method, int taps, String seconds);

  /// No description provided for @usabilityMethodSentence.
  ///
  /// In ko, this message translates to:
  /// **'문장'**
  String get usabilityMethodSentence;

  /// No description provided for @usabilityMethodVoice.
  ///
  /// In ko, this message translates to:
  /// **'음성'**
  String get usabilityMethodVoice;

  /// No description provided for @usabilityMethodQuick.
  ///
  /// In ko, this message translates to:
  /// **'간편 입력'**
  String get usabilityMethodQuick;

  /// No description provided for @usabilityMethodTile.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 기록'**
  String get usabilityMethodTile;

  /// No description provided for @usabilityMethodPhoto.
  ///
  /// In ko, this message translates to:
  /// **'사진'**
  String get usabilityMethodPhoto;

  /// No description provided for @usabilityMethodOther.
  ///
  /// In ko, this message translates to:
  /// **'기타'**
  String get usabilityMethodOther;

  /// No description provided for @usabilityMethodNone.
  ///
  /// In ko, this message translates to:
  /// **'저장 없음'**
  String get usabilityMethodNone;

  /// No description provided for @usabilityEndSaved.
  ///
  /// In ko, this message translates to:
  /// **'성공'**
  String get usabilityEndSaved;

  /// No description provided for @usabilityEndStopped.
  ///
  /// In ko, this message translates to:
  /// **'중단'**
  String get usabilityEndStopped;

  /// No description provided for @usabilityEndSkipped.
  ///
  /// In ko, this message translates to:
  /// **'건너뜀'**
  String get usabilityEndSkipped;

  /// No description provided for @usabilityCorrected.
  ///
  /// In ko, this message translates to:
  /// **'정정함'**
  String get usabilityCorrected;

  /// No description provided for @usabilityWrongSaves.
  ///
  /// In ko, this message translates to:
  /// **'다른 종류로 {n}번 저장'**
  String usabilityWrongSaves(int n);

  /// No description provided for @usabilityByMethod.
  ///
  /// In ko, this message translates to:
  /// **'입력 방식별 평균(성공한 시도)'**
  String get usabilityByMethod;

  /// No description provided for @usabilityStatLine.
  ///
  /// In ko, this message translates to:
  /// **'{n}회 · 탭 평균 {meanTaps}(중앙값 {medianTaps}) · 평균 {meanSeconds}초(중앙값 {medianSeconds}초)'**
  String usabilityStatLine(
    int n,
    String meanTaps,
    String medianTaps,
    String meanSeconds,
    String medianSeconds,
  );

  /// No description provided for @usabilityByParticipant.
  ///
  /// In ko, this message translates to:
  /// **'참가자별 기록'**
  String get usabilityByParticipant;

  /// No description provided for @usabilityEmpty.
  ///
  /// In ko, this message translates to:
  /// **'아직 측정한 시도가 없어요.\n설정에서 사용성 측정을 켜면 화면에 측정 패널이 떠요.'**
  String get usabilityEmpty;

  /// No description provided for @usabilityExport.
  ///
  /// In ko, this message translates to:
  /// **'CSV 내보내기'**
  String get usabilityExport;

  /// No description provided for @usabilityCopy.
  ///
  /// In ko, this message translates to:
  /// **'CSV 복사'**
  String get usabilityCopy;

  /// No description provided for @usabilityCopied.
  ///
  /// In ko, this message translates to:
  /// **'CSV를 클립보드에 복사했어요'**
  String get usabilityCopied;

  /// No description provided for @usabilityClear.
  ///
  /// In ko, this message translates to:
  /// **'모두 지우기'**
  String get usabilityClear;

  /// No description provided for @usabilityClearTitle.
  ///
  /// In ko, this message translates to:
  /// **'측정 기록을 모두 지울까요?'**
  String get usabilityClearTitle;

  /// No description provided for @usabilityClearBody.
  ///
  /// In ko, this message translates to:
  /// **'참가자 목록과 시도 기록이 이 기기에서 지워져요. 남기려면 먼저 CSV로 내보내 두세요.'**
  String get usabilityClearBody;

  /// No description provided for @usabilityCleared.
  ///
  /// In ko, this message translates to:
  /// **'측정 기록을 지웠어요'**
  String get usabilityCleared;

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

  /// No description provided for @chipStreak.
  ///
  /// In ko, this message translates to:
  /// **'연속 {n}일'**
  String chipStreak(int n);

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

  /// No description provided for @todayCardTitle.
  ///
  /// In ko, this message translates to:
  /// **'오늘 할 일'**
  String get todayCardTitle;

  /// No description provided for @todayAllDone.
  ///
  /// In ko, this message translates to:
  /// **'오늘 몫 끝! 잘했어요'**
  String get todayAllDone;

  /// No description provided for @nextTaskPrefix.
  ///
  /// In ko, this message translates to:
  /// **'다음: {title}'**
  String nextTaskPrefix(String title);

  /// No description provided for @overdueMoveToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘로'**
  String get overdueMoveToday;

  /// No description provided for @overdueMovedN.
  ///
  /// In ko, this message translates to:
  /// **'{n}개를 오늘로 옮겼어요'**
  String overdueMovedN(int n);

  /// No description provided for @xpSuffix.
  ///
  /// In ko, this message translates to:
  /// **'XP'**
  String get xpSuffix;

  /// No description provided for @xpToNextLevel.
  ///
  /// In ko, this message translates to:
  /// **'다음 레벨까지 {n} XP'**
  String xpToNextLevel(int n);

  /// No description provided for @inputHint.
  ///
  /// In ko, this message translates to:
  /// **'예: 커피 4500원 · 3시 회의'**
  String get inputHint;

  /// No description provided for @inputHintGoals.
  ///
  /// In ko, this message translates to:
  /// **'예: 토익 900점 목표 만들어줘'**
  String get inputHintGoals;

  /// No description provided for @inputHintCalendar.
  ///
  /// In ko, this message translates to:
  /// **'예: 금 7시 저녁 약속'**
  String get inputHintCalendar;

  /// No description provided for @inputHintExpenses.
  ///
  /// In ko, this message translates to:
  /// **'예: 점심 9000원'**
  String get inputHintExpenses;

  /// No description provided for @voiceStart.
  ///
  /// In ko, this message translates to:
  /// **'음성 입력'**
  String get voiceStart;

  /// No description provided for @voiceStop.
  ///
  /// In ko, this message translates to:
  /// **'듣기 멈추기'**
  String get voiceStop;

  /// No description provided for @voiceListening.
  ///
  /// In ko, this message translates to:
  /// **'듣고 있어요…'**
  String get voiceListening;

  /// No description provided for @voiceUnavailable.
  ///
  /// In ko, this message translates to:
  /// **'마이크를 쓸 수 없어요'**
  String get voiceUnavailable;

  /// No description provided for @voiceNothingHeard.
  ///
  /// In ko, this message translates to:
  /// **'잘 들리지 않았어요. 다시 말해 주세요'**
  String get voiceNothingHeard;

  /// No description provided for @clarifyDismiss.
  ///
  /// In ko, this message translates to:
  /// **'질문 닫기'**
  String get clarifyDismiss;

  /// No description provided for @clarifyAnswerHint.
  ///
  /// In ko, this message translates to:
  /// **'답을 고르거나 직접 입력해 주세요'**
  String get clarifyAnswerHint;

  /// No description provided for @clarifyAm.
  ///
  /// In ko, this message translates to:
  /// **'오전 {hour}시'**
  String clarifyAm(int hour);

  /// No description provided for @clarifyPm.
  ///
  /// In ko, this message translates to:
  /// **'오후 {hour}시'**
  String clarifyPm(int hour);

  /// No description provided for @clarifyToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘'**
  String get clarifyToday;

  /// No description provided for @clarifyTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일'**
  String get clarifyTomorrow;

  /// No description provided for @clarifyDayAfter.
  ///
  /// In ko, this message translates to:
  /// **'모레'**
  String get clarifyDayAfter;

  /// No description provided for @clarifyPickDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜 고르기'**
  String get clarifyPickDate;

  /// No description provided for @clarifyPickTime.
  ///
  /// In ko, this message translates to:
  /// **'시간 고르기'**
  String get clarifyPickTime;

  /// No description provided for @suggestRecent.
  ///
  /// In ko, this message translates to:
  /// **'최근 입력'**
  String get suggestRecent;

  /// No description provided for @suggestEdit.
  ///
  /// In ko, this message translates to:
  /// **'고쳐서 입력'**
  String get suggestEdit;

  /// No description provided for @suggestHide.
  ///
  /// In ko, this message translates to:
  /// **'이 제안 숨기기'**
  String get suggestHide;

  /// No description provided for @suggestAccept.
  ///
  /// In ko, this message translates to:
  /// **'Tab 키로 채우기'**
  String get suggestAccept;

  /// No description provided for @timePatternPrompt.
  ///
  /// In ko, this message translates to:
  /// **'평소 이 시간쯤 — {slot} {what} {amount} 기록할까요?'**
  String timePatternPrompt(String slot, String what, String amount);

  /// No description provided for @timePatternChip.
  ///
  /// In ko, this message translates to:
  /// **'{slot} {what} {amount}'**
  String timePatternChip(String slot, String what, String amount);

  /// No description provided for @timePatternChipTooltip.
  ///
  /// In ko, this message translates to:
  /// **'평소 이 시간쯤 기록해요 · 누르면 바로 기록'**
  String get timePatternChipTooltip;

  /// No description provided for @timePatternRecord.
  ///
  /// In ko, this message translates to:
  /// **'기록'**
  String get timePatternRecord;

  /// No description provided for @timePatternNotToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘은 아니에요'**
  String get timePatternNotToday;

  /// No description provided for @timePatternMuted.
  ///
  /// In ko, this message translates to:
  /// **'이 제안은 {days}일 동안 쉬어요'**
  String timePatternMuted(int days);

  /// No description provided for @timePatternFact.
  ///
  /// In ko, this message translates to:
  /// **'{day} {time}쯤 {what} {amount}'**
  String timePatternFact(String day, String time, String what, String amount);

  /// No description provided for @learnTimePatternsTitle.
  ///
  /// In ko, this message translates to:
  /// **'이 시간쯤 기록 제안'**
  String get learnTimePatternsTitle;

  /// No description provided for @learnTimePatternsDesc.
  ///
  /// In ko, this message translates to:
  /// **'평소 같은 시간에 기록하던 지출을 그 시간쯤 홈과 입력창에서 먼저 물어봐요'**
  String get learnTimePatternsDesc;

  /// No description provided for @slotMorning.
  ///
  /// In ko, this message translates to:
  /// **'아침'**
  String get slotMorning;

  /// No description provided for @slotLunch.
  ///
  /// In ko, this message translates to:
  /// **'점심'**
  String get slotLunch;

  /// No description provided for @slotAfternoon.
  ///
  /// In ko, this message translates to:
  /// **'오후'**
  String get slotAfternoon;

  /// No description provided for @slotEvening.
  ///
  /// In ko, this message translates to:
  /// **'저녁'**
  String get slotEvening;

  /// No description provided for @slotNight.
  ///
  /// In ko, this message translates to:
  /// **'밤'**
  String get slotNight;

  /// No description provided for @dayKindWeekday.
  ///
  /// In ko, this message translates to:
  /// **'평일'**
  String get dayKindWeekday;

  /// No description provided for @dayKindWeekend.
  ///
  /// In ko, this message translates to:
  /// **'주말'**
  String get dayKindWeekend;

  /// No description provided for @favoriteOffer.
  ///
  /// In ko, this message translates to:
  /// **'\'{label}\'{josa} 즐겨찾기로 둘까요?'**
  String favoriteOffer(String label, String josa);

  /// No description provided for @favoriteOfferPin.
  ///
  /// In ko, this message translates to:
  /// **'두기'**
  String get favoriteOfferPin;

  /// No description provided for @favoriteOfferNo.
  ///
  /// In ko, this message translates to:
  /// **'아니요'**
  String get favoriteOfferNo;

  /// No description provided for @favoriteChipTooltip.
  ///
  /// In ko, this message translates to:
  /// **'즐겨찾기 · 누르면 바로 저장'**
  String get favoriteChipTooltip;

  /// No description provided for @favoriteAdd.
  ///
  /// In ko, this message translates to:
  /// **'즐겨찾기에 두기'**
  String get favoriteAdd;

  /// No description provided for @favoriteRemove.
  ///
  /// In ko, this message translates to:
  /// **'즐겨찾기에서 빼기'**
  String get favoriteRemove;

  /// No description provided for @favoriteFact.
  ///
  /// In ko, this message translates to:
  /// **'\'{label}\'{josa} 즐겨찾기로 뒀어요'**
  String favoriteFact(String label, String josa);

  /// No description provided for @learnFavoritesTitle.
  ///
  /// In ko, this message translates to:
  /// **'즐겨찾기 제안'**
  String get learnFavoritesTitle;

  /// No description provided for @learnFavoritesDesc.
  ///
  /// In ko, this message translates to:
  /// **'같은 입력을 30일 안에 세 번 저장하면 즐겨찾기로 둘지 한 번 물어봐요. 즐겨찾기는 입력창 칩 줄 맨 앞에 별로 보이고, 초기화해도 남아요'**
  String get learnFavoritesDesc;

  /// No description provided for @learnedTitle.
  ///
  /// In ko, this message translates to:
  /// **'D-AI-LY가 배운 것'**
  String get learnedTitle;

  /// No description provided for @learnedHeader.
  ///
  /// In ko, this message translates to:
  /// **'기기 안 기록으로만 배우고, 서버로 보내지 않아요.'**
  String get learnedHeader;

  /// No description provided for @learnedSectionInput.
  ///
  /// In ko, this message translates to:
  /// **'입력 습관'**
  String get learnedSectionInput;

  /// No description provided for @learnedSectionMoney.
  ///
  /// In ko, this message translates to:
  /// **'가계부'**
  String get learnedSectionMoney;

  /// No description provided for @learnedSectionSchedule.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get learnedSectionSchedule;

  /// No description provided for @learnedEmpty.
  ///
  /// In ko, this message translates to:
  /// **'아직 배운 게 없어요. 쓰다 보면 여기에 쌓여요.'**
  String get learnedEmpty;

  /// No description provided for @learnedOffNote.
  ///
  /// In ko, this message translates to:
  /// **'꺼 뒀어요. 배운 것은 남아 있고, 다시 켜면 써요.'**
  String get learnedOffNote;

  /// No description provided for @learnedReset.
  ///
  /// In ko, this message translates to:
  /// **'처음부터 다시 배우기'**
  String get learnedReset;

  /// No description provided for @learnedResetConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'처음부터 다시 배울까요?'**
  String get learnedResetConfirmTitle;

  /// No description provided for @learnedResetConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'지금까지 \'{title}\'에서 배운 것을 잊고 지금부터 다시 배워요. 적어 둔 기록은 지우지 않아요.'**
  String learnedResetConfirmBody(String title);

  /// No description provided for @learnedResetAction.
  ///
  /// In ko, this message translates to:
  /// **'다시 배우기'**
  String get learnedResetAction;

  /// No description provided for @learnedResetDone.
  ///
  /// In ko, this message translates to:
  /// **'\'{title}\' 학습을 처음부터 다시 시작했어요'**
  String learnedResetDone(String title);

  /// No description provided for @learnedSettingsSub.
  ///
  /// In ko, this message translates to:
  /// **'기기 안 기록으로 배운 것을 보고, 끄거나 다시 배우게 해요'**
  String get learnedSettingsSub;

  /// No description provided for @learnedSettingsCount.
  ///
  /// In ko, this message translates to:
  /// **'{count}가지를 배우는 중'**
  String learnedSettingsCount(int count);

  /// No description provided for @learnedSettingsAllOff.
  ///
  /// In ko, this message translates to:
  /// **'모두 꺼 뒀어요'**
  String get learnedSettingsAllOff;

  /// No description provided for @learnedViewLink.
  ///
  /// In ko, this message translates to:
  /// **'배운 것 보기'**
  String get learnedViewLink;

  /// No description provided for @clipboardOffer.
  ///
  /// In ko, this message translates to:
  /// **'복사한 문장: \'{text}\''**
  String clipboardOffer(String text);

  /// No description provided for @clipboardInsert.
  ///
  /// In ko, this message translates to:
  /// **'넣기'**
  String get clipboardInsert;

  /// No description provided for @clipboardDismiss.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get clipboardDismiss;

  /// No description provided for @shareOffer.
  ///
  /// In ko, this message translates to:
  /// **'공유한 문장: \'{text}\''**
  String shareOffer(String text);

  /// No description provided for @shareImageReceipt.
  ///
  /// In ko, this message translates to:
  /// **'영수증으로 읽기'**
  String get shareImageReceipt;

  /// No description provided for @shareImageSchedule.
  ///
  /// In ko, this message translates to:
  /// **'일정 사진으로 읽기'**
  String get shareImageSchedule;

  /// No description provided for @moodDialogTitle.
  ///
  /// In ko, this message translates to:
  /// **'오늘 기분은 어때요?'**
  String get moodDialogTitle;

  /// No description provided for @moodLogButton.
  ///
  /// In ko, this message translates to:
  /// **'오늘 기분 기록'**
  String get moodLogButton;

  /// No description provided for @moodTrend.
  ///
  /// In ko, this message translates to:
  /// **'추이 보기'**
  String get moodTrend;

  /// No description provided for @commonEdit.
  ///
  /// In ko, this message translates to:
  /// **'수정'**
  String get commonEdit;

  /// No description provided for @commonDelete.
  ///
  /// In ko, this message translates to:
  /// **'삭제'**
  String get commonDelete;

  /// No description provided for @commonSave.
  ///
  /// In ko, this message translates to:
  /// **'저장'**
  String get commonSave;

  /// No description provided for @commonClose.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get commonClose;

  /// No description provided for @typeHabit.
  ///
  /// In ko, this message translates to:
  /// **'습관'**
  String get typeHabit;

  /// No description provided for @typeSaving.
  ///
  /// In ko, this message translates to:
  /// **'저축'**
  String get typeSaving;

  /// No description provided for @typeProject.
  ///
  /// In ko, this message translates to:
  /// **'프로젝트'**
  String get typeProject;

  /// No description provided for @amountWon.
  ///
  /// In ko, this message translates to:
  /// **'{n}원'**
  String amountWon(int n);

  /// No description provided for @loadFailed.
  ///
  /// In ko, this message translates to:
  /// **'불러오지 못했어요: {e}'**
  String loadFailed(String e);

  /// No description provided for @goalsTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표'**
  String get goalsTitle;

  /// No description provided for @goalsEmptyTitle.
  ///
  /// In ko, this message translates to:
  /// **'아직 목표가 없어요'**
  String get goalsEmptyTitle;

  /// No description provided for @goalsEmptySub.
  ///
  /// In ko, this message translates to:
  /// **'아래 입력창에 입력해 보세요.\n예: \"3개월 안에 자격증 따기\"\n\"12월까지 300만원 모으기\"'**
  String get goalsEmptySub;

  /// No description provided for @emptyCtaAddGoal.
  ///
  /// In ko, this message translates to:
  /// **'첫 목표 만들기'**
  String get emptyCtaAddGoal;

  /// No description provided for @goalQuickTitle.
  ///
  /// In ko, this message translates to:
  /// **'어떤 목표인가요?'**
  String get goalQuickTitle;

  /// No description provided for @goalQuickManual.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get goalQuickManual;

  /// No description provided for @goalKindExam.
  ///
  /// In ko, this message translates to:
  /// **'시험·자격증'**
  String get goalKindExam;

  /// No description provided for @goalKindWorkout.
  ///
  /// In ko, this message translates to:
  /// **'운동 습관'**
  String get goalKindWorkout;

  /// No description provided for @goalKindStudy.
  ///
  /// In ko, this message translates to:
  /// **'공부 습관'**
  String get goalKindStudy;

  /// No description provided for @goalKindReading.
  ///
  /// In ko, this message translates to:
  /// **'독서'**
  String get goalKindReading;

  /// No description provided for @goalQuickBack.
  ///
  /// In ko, this message translates to:
  /// **'목표 다시 고르기'**
  String get goalQuickBack;

  /// No description provided for @goalQuickTitleLabel.
  ///
  /// In ko, this message translates to:
  /// **'목표 이름'**
  String get goalQuickTitleLabel;

  /// 목표 간편 만들기 머리의 기간 요약('4주 · 11월 20일까지').
  ///
  /// In ko, this message translates to:
  /// **'{weeks}주 · {date}까지'**
  String goalQuickPeriod(int weeks, String date);

  /// No description provided for @goalQuickPeriodLabel.
  ///
  /// In ko, this message translates to:
  /// **'기간'**
  String get goalQuickPeriodLabel;

  /// No description provided for @goalWeeks.
  ///
  /// In ko, this message translates to:
  /// **'{n}주'**
  String goalWeeks(int n);

  /// No description provided for @goalQuickScoreLabel.
  ///
  /// In ko, this message translates to:
  /// **'목표 점수'**
  String get goalQuickScoreLabel;

  /// No description provided for @goalScore.
  ///
  /// In ko, this message translates to:
  /// **'{n}점'**
  String goalScore(int n);

  /// No description provided for @goalToeicName.
  ///
  /// In ko, this message translates to:
  /// **'토익'**
  String get goalToeicName;

  /// 점수 목표의 제목('토익 900점').
  ///
  /// In ko, this message translates to:
  /// **'{name} {score}점'**
  String goalTitleScore(String name, int score);

  /// No description provided for @goalQuickFreqLabel.
  ///
  /// In ko, this message translates to:
  /// **'빈도'**
  String get goalQuickFreqLabel;

  /// No description provided for @goalFreqDaily.
  ///
  /// In ko, this message translates to:
  /// **'매일'**
  String get goalFreqDaily;

  /// No description provided for @goalFreqWeekly.
  ///
  /// In ko, this message translates to:
  /// **'주 {n}회'**
  String goalFreqWeekly(int n);

  /// No description provided for @goalQuickAmountLabel.
  ///
  /// In ko, this message translates to:
  /// **'한 번에'**
  String get goalQuickAmountLabel;

  /// No description provided for @goalAmountPages.
  ///
  /// In ko, this message translates to:
  /// **'{n}쪽'**
  String goalAmountPages(int n);

  /// No description provided for @goalAmountChapters.
  ///
  /// In ko, this message translates to:
  /// **'{n}장'**
  String goalAmountChapters(int n);

  /// No description provided for @goalActWorkout.
  ///
  /// In ko, this message translates to:
  /// **'운동'**
  String get goalActWorkout;

  /// No description provided for @goalActStudy.
  ///
  /// In ko, this message translates to:
  /// **'공부'**
  String get goalActStudy;

  /// No description provided for @goalActReading.
  ///
  /// In ko, this message translates to:
  /// **'독서'**
  String get goalActReading;

  /// 습관 목표의 제목('매일 30분 운동'). 고르지 않은 빈도·양은 빈칸으로 빠진다.
  ///
  /// In ko, this message translates to:
  /// **'{freq} {amount} {activity}'**
  String goalTitleHabit(String freq, String amount, String activity);

  /// No description provided for @goalTitleExam.
  ///
  /// In ko, this message translates to:
  /// **'시험 준비'**
  String get goalTitleExam;

  /// No description provided for @goalTitleProject.
  ///
  /// In ko, this message translates to:
  /// **'프로젝트 완성'**
  String get goalTitleProject;

  /// No description provided for @goalQuickPurposeLabel.
  ///
  /// In ko, this message translates to:
  /// **'목적'**
  String get goalQuickPurposeLabel;

  /// No description provided for @goalPurposeTrip.
  ///
  /// In ko, this message translates to:
  /// **'여행'**
  String get goalPurposeTrip;

  /// No description provided for @goalPurposeEmergency.
  ///
  /// In ko, this message translates to:
  /// **'비상금'**
  String get goalPurposeEmergency;

  /// No description provided for @goalPurposeGadget.
  ///
  /// In ko, this message translates to:
  /// **'전자기기'**
  String get goalPurposeGadget;

  /// No description provided for @goalPurposeGift.
  ///
  /// In ko, this message translates to:
  /// **'선물'**
  String get goalPurposeGift;

  /// No description provided for @goalPurposeOther.
  ///
  /// In ko, this message translates to:
  /// **'기타'**
  String get goalPurposeOther;

  /// No description provided for @goalSavingTrip.
  ///
  /// In ko, this message translates to:
  /// **'여행 자금'**
  String get goalSavingTrip;

  /// No description provided for @goalSavingEmergency.
  ///
  /// In ko, this message translates to:
  /// **'비상금'**
  String get goalSavingEmergency;

  /// No description provided for @goalSavingGadget.
  ///
  /// In ko, this message translates to:
  /// **'전자기기 자금'**
  String get goalSavingGadget;

  /// No description provided for @goalSavingGift.
  ///
  /// In ko, this message translates to:
  /// **'선물 자금'**
  String get goalSavingGift;

  /// 저축 목표의 제목('여행 자금 100만 원').
  ///
  /// In ko, this message translates to:
  /// **'{purpose} {amount}'**
  String goalTitleSaving(String purpose, String amount);

  /// No description provided for @goalTitleSaveAmount.
  ///
  /// In ko, this message translates to:
  /// **'{amount} 모으기'**
  String goalTitleSaveAmount(String amount);

  /// No description provided for @goalQuickPickAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액 고르기'**
  String get goalQuickPickAmount;

  /// No description provided for @goalQuickMakePlan.
  ///
  /// In ko, this message translates to:
  /// **'계획 만들기'**
  String get goalQuickMakePlan;

  /// No description provided for @goalQuickPlanning.
  ///
  /// In ko, this message translates to:
  /// **'계획을 만드는 중…'**
  String get goalQuickPlanning;

  /// No description provided for @goalQuickNeedAmount.
  ///
  /// In ko, this message translates to:
  /// **'목표 금액을 골라 주세요'**
  String get goalQuickNeedAmount;

  /// No description provided for @goalQuickOffline.
  ///
  /// In ko, this message translates to:
  /// **'오프라인이라 계획을 만들 수 없어요. 연결되면 다시 눌러 주세요.'**
  String get goalQuickOffline;

  /// No description provided for @goalQuickWithoutPlan.
  ///
  /// In ko, this message translates to:
  /// **'계획 없이 만들기'**
  String get goalQuickWithoutPlan;

  /// No description provided for @goalQuickCreated.
  ///
  /// In ko, this message translates to:
  /// **'{title} 목표를 만들었어요'**
  String goalQuickCreated(String title);

  /// No description provided for @goalCreateUndone.
  ///
  /// In ko, this message translates to:
  /// **'목표 만들기를 되돌렸어요'**
  String get goalCreateUndone;

  /// No description provided for @tooltipSavingAlloc.
  ///
  /// In ko, this message translates to:
  /// **'저축 배분'**
  String get tooltipSavingAlloc;

  /// No description provided for @tooltipArchive.
  ///
  /// In ko, this message translates to:
  /// **'아카이브'**
  String get tooltipArchive;

  /// No description provided for @tooltipAddGoal.
  ///
  /// In ko, this message translates to:
  /// **'목표 추가'**
  String get tooltipAddGoal;

  /// No description provided for @tooltipNudge.
  ///
  /// In ko, this message translates to:
  /// **'알림'**
  String get tooltipNudge;

  /// No description provided for @tooltipSearch.
  ///
  /// In ko, this message translates to:
  /// **'검색'**
  String get tooltipSearch;

  /// No description provided for @tooltipSettings.
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get tooltipSettings;

  /// No description provided for @editGoal.
  ///
  /// In ko, this message translates to:
  /// **'목표 수정'**
  String get editGoal;

  /// No description provided for @deadlineNone.
  ///
  /// In ko, this message translates to:
  /// **'마감일 없음'**
  String get deadlineNone;

  /// No description provided for @pickDeadline.
  ///
  /// In ko, this message translates to:
  /// **'마감일 선택'**
  String get pickDeadline;

  /// No description provided for @taskEmpty.
  ///
  /// In ko, this message translates to:
  /// **'확정된 태스크가 없어요.'**
  String get taskEmpty;

  /// No description provided for @abandon.
  ///
  /// In ko, this message translates to:
  /// **'포기'**
  String get abandon;

  /// No description provided for @goalOpen.
  ///
  /// In ko, this message translates to:
  /// **'자세히 보기'**
  String get goalOpen;

  /// No description provided for @goalAbandoned.
  ///
  /// In ko, this message translates to:
  /// **'목표를 포기했어요.'**
  String get goalAbandoned;

  /// No description provided for @goalDeleteConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표 삭제'**
  String get goalDeleteConfirmTitle;

  /// No description provided for @goalDeleteConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'\'{title}\' 목표를 지울까요?'**
  String goalDeleteConfirmBody(String title);

  /// No description provided for @goalDeleteConfirmTasks.
  ///
  /// In ko, this message translates to:
  /// **'할 일 {count}개도 함께 지워요.'**
  String goalDeleteConfirmTasks(int count);

  /// No description provided for @goalDeleted.
  ///
  /// In ko, this message translates to:
  /// **'목표를 지웠어요.'**
  String get goalDeleted;

  /// No description provided for @reschedule.
  ///
  /// In ko, this message translates to:
  /// **'재조정'**
  String get reschedule;

  /// No description provided for @savingDeposit.
  ///
  /// In ko, this message translates to:
  /// **'입금'**
  String get savingDeposit;

  /// No description provided for @savingDepositNotSplit.
  ///
  /// In ko, this message translates to:
  /// **'자동으로 나누지 않았어요. 하위 목표를 눌러 직접 입금해 주세요.'**
  String get savingDepositNotSplit;

  /// No description provided for @savingDepositFull.
  ///
  /// In ko, this message translates to:
  /// **'이미 목표 금액을 다 모았어요.'**
  String get savingDepositFull;

  /// No description provided for @savingSubBtn.
  ///
  /// In ko, this message translates to:
  /// **'하위'**
  String get savingSubBtn;

  /// No description provided for @addSubGoal.
  ///
  /// In ko, this message translates to:
  /// **'하위 목표 추가'**
  String get addSubGoal;

  /// No description provided for @subTitleHint.
  ///
  /// In ko, this message translates to:
  /// **'제목 (예: 항공)'**
  String get subTitleHint;

  /// No description provided for @targetAmount.
  ///
  /// In ko, this message translates to:
  /// **'목표 금액'**
  String get targetAmount;

  /// No description provided for @ratioWeight.
  ///
  /// In ko, this message translates to:
  /// **'비율 가중치'**
  String get ratioWeight;

  /// No description provided for @amountLabel.
  ///
  /// In ko, this message translates to:
  /// **'금액'**
  String get amountLabel;

  /// No description provided for @taskLoadError.
  ///
  /// In ko, this message translates to:
  /// **'태스크를 불러오지 못했어요: {e}'**
  String taskLoadError(String e);

  /// No description provided for @recommendedTasks.
  ///
  /// In ko, this message translates to:
  /// **'추천 태스크 ({n}주)'**
  String recommendedTasks(int n);

  /// No description provided for @confirmCount.
  ///
  /// In ko, this message translates to:
  /// **'{n}개 확정'**
  String confirmCount(int n);

  /// No description provided for @weekN.
  ///
  /// In ko, this message translates to:
  /// **'{n}주차'**
  String weekN(String n);

  /// No description provided for @rescheduleTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표 재조정'**
  String get rescheduleTitle;

  /// No description provided for @modeRedistribute.
  ///
  /// In ko, this message translates to:
  /// **'재분배'**
  String get modeRedistribute;

  /// No description provided for @modeSprint.
  ///
  /// In ko, this message translates to:
  /// **'집중'**
  String get modeSprint;

  /// No description provided for @modeExtend.
  ///
  /// In ko, this message translates to:
  /// **'연장'**
  String get modeExtend;

  /// No description provided for @extendPrefix.
  ///
  /// In ko, this message translates to:
  /// **'연장: '**
  String get extendPrefix;

  /// No description provided for @weeksN.
  ///
  /// In ko, this message translates to:
  /// **'{n}주'**
  String weeksN(int n);

  /// No description provided for @proposalN.
  ///
  /// In ko, this message translates to:
  /// **'재조정 안 ({n}개)'**
  String proposalN(int n);

  /// No description provided for @previewBtn.
  ///
  /// In ko, this message translates to:
  /// **'미리보기'**
  String get previewBtn;

  /// No description provided for @applyBtn.
  ///
  /// In ko, this message translates to:
  /// **'적용'**
  String get applyBtn;

  /// No description provided for @applyFailed.
  ///
  /// In ko, this message translates to:
  /// **'적용에 실패했어요: {e}'**
  String applyFailed(String e);

  /// No description provided for @rescheduleFailed.
  ///
  /// In ko, this message translates to:
  /// **'재조정 안을 받지 못했어요.'**
  String get rescheduleFailed;

  /// No description provided for @calTitle.
  ///
  /// In ko, this message translates to:
  /// **'캘린더'**
  String get calTitle;

  /// No description provided for @tooltipAddEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정 추가'**
  String get tooltipAddEvent;

  /// No description provided for @calDayEmpty.
  ///
  /// In ko, this message translates to:
  /// **'이 날 일정이 없어요.'**
  String get calDayEmpty;

  /// No description provided for @calJumpToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘로 이동'**
  String get calJumpToday;

  /// No description provided for @calTodayLabel.
  ///
  /// In ko, this message translates to:
  /// **'오늘'**
  String get calTodayLabel;

  /// No description provided for @calAddForDay.
  ///
  /// In ko, this message translates to:
  /// **'이 날에 일정 추가'**
  String get calAddForDay;

  /// No description provided for @editEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정 수정'**
  String get editEvent;

  /// No description provided for @titleLabel.
  ///
  /// In ko, this message translates to:
  /// **'제목'**
  String get titleLabel;

  /// No description provided for @weekdaysNarrow.
  ///
  /// In ko, this message translates to:
  /// **'일,월,화,수,목,금,토'**
  String get weekdaysNarrow;

  /// No description provided for @addEventTitle.
  ///
  /// In ko, this message translates to:
  /// **'일정 추가'**
  String get addEventTitle;

  /// No description provided for @titleRequired.
  ///
  /// In ko, this message translates to:
  /// **'제목 (필수)'**
  String get titleRequired;

  /// No description provided for @repeatNone.
  ///
  /// In ko, this message translates to:
  /// **'반복 없음'**
  String get repeatNone;

  /// No description provided for @repeatDaily.
  ///
  /// In ko, this message translates to:
  /// **'매일'**
  String get repeatDaily;

  /// No description provided for @repeatWeekly.
  ///
  /// In ko, this message translates to:
  /// **'매주'**
  String get repeatWeekly;

  /// No description provided for @repeatMonthly.
  ///
  /// In ko, this message translates to:
  /// **'매월'**
  String get repeatMonthly;

  /// No description provided for @enterTitle.
  ///
  /// In ko, this message translates to:
  /// **'제목을 입력해 주세요.'**
  String get enterTitle;

  /// No description provided for @calAlarmToggle.
  ///
  /// In ko, this message translates to:
  /// **'알림'**
  String get calAlarmToggle;

  /// No description provided for @calClearTime.
  ///
  /// In ko, this message translates to:
  /// **'시간 지우기'**
  String get calClearTime;

  /// No description provided for @eventEndTime.
  ///
  /// In ko, this message translates to:
  /// **'끝 시각'**
  String get eventEndTime;

  /// No description provided for @eventEndBeforeStart.
  ///
  /// In ko, this message translates to:
  /// **'끝 시각은 시작보다 늦어야 해요'**
  String get eventEndBeforeStart;

  /// No description provided for @eventUsualLength.
  ///
  /// In ko, this message translates to:
  /// **'평소 {length}'**
  String eventUsualLength(String length);

  /// No description provided for @quickEventTitle.
  ///
  /// In ko, this message translates to:
  /// **'무슨 일정인가요?'**
  String get quickEventTitle;

  /// No description provided for @quickEventTypeTitle.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get quickEventTypeTitle;

  /// No description provided for @quickEventTitleHint.
  ///
  /// In ko, this message translates to:
  /// **'일정 제목'**
  String get quickEventTitleHint;

  /// No description provided for @quickEventNext.
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get quickEventNext;

  /// No description provided for @quickEventBackToTitles.
  ///
  /// In ko, this message translates to:
  /// **'제목 다시 고르기'**
  String get quickEventBackToTitles;

  /// No description provided for @quickEventPickDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜 고르기'**
  String get quickEventPickDate;

  /// No description provided for @quickEventAm.
  ///
  /// In ko, this message translates to:
  /// **'오전'**
  String get quickEventAm;

  /// No description provided for @quickEventPm.
  ///
  /// In ko, this message translates to:
  /// **'오후'**
  String get quickEventPm;

  /// No description provided for @quickEventHourAm.
  ///
  /// In ko, this message translates to:
  /// **'오전 {h}시'**
  String quickEventHourAm(int h);

  /// No description provided for @quickEventHourPm.
  ///
  /// In ko, this message translates to:
  /// **'오후 {h}시'**
  String quickEventHourPm(int h);

  /// No description provided for @quickEventSaved.
  ///
  /// In ko, this message translates to:
  /// **'{title} 일정을 저장했어요'**
  String quickEventSaved(String title);

  /// No description provided for @quickEventUndone.
  ///
  /// In ko, this message translates to:
  /// **'일정 저장을 되돌렸어요'**
  String get quickEventUndone;

  /// No description provided for @eventTemplateMeeting.
  ///
  /// In ko, this message translates to:
  /// **'회의'**
  String get eventTemplateMeeting;

  /// No description provided for @eventTemplateAppointment.
  ///
  /// In ko, this message translates to:
  /// **'약속'**
  String get eventTemplateAppointment;

  /// No description provided for @eventTemplateMeal.
  ///
  /// In ko, this message translates to:
  /// **'식사'**
  String get eventTemplateMeal;

  /// No description provided for @eventTemplateWorkout.
  ///
  /// In ko, this message translates to:
  /// **'운동'**
  String get eventTemplateWorkout;

  /// No description provided for @eventTemplateHospital.
  ///
  /// In ko, this message translates to:
  /// **'병원'**
  String get eventTemplateHospital;

  /// No description provided for @eventTemplateLesson.
  ///
  /// In ko, this message translates to:
  /// **'수업'**
  String get eventTemplateLesson;

  /// No description provided for @eventTemplateStudy.
  ///
  /// In ko, this message translates to:
  /// **'공부'**
  String get eventTemplateStudy;

  /// No description provided for @eventTemplateBirthday.
  ///
  /// In ko, this message translates to:
  /// **'생일'**
  String get eventTemplateBirthday;

  /// No description provided for @eventTemplateTrip.
  ///
  /// In ko, this message translates to:
  /// **'여행'**
  String get eventTemplateTrip;

  /// No description provided for @eventTemplateBeauty.
  ///
  /// In ko, this message translates to:
  /// **'미용'**
  String get eventTemplateBeauty;

  /// No description provided for @eventTemplateShopping.
  ///
  /// In ko, this message translates to:
  /// **'쇼핑'**
  String get eventTemplateShopping;

  /// No description provided for @eventTemplateOther.
  ///
  /// In ko, this message translates to:
  /// **'기타'**
  String get eventTemplateOther;

  /// No description provided for @quickAlarmTitle.
  ///
  /// In ko, this message translates to:
  /// **'무슨 알람인가요?'**
  String get quickAlarmTitle;

  /// No description provided for @quickAlarmTypeLabel.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get quickAlarmTypeLabel;

  /// No description provided for @quickAlarmLabelHint.
  ///
  /// In ko, this message translates to:
  /// **'알람 이름'**
  String get quickAlarmLabelHint;

  /// No description provided for @quickAlarmBackToLabels.
  ///
  /// In ko, this message translates to:
  /// **'이름 다시 고르기'**
  String get quickAlarmBackToLabels;

  /// No description provided for @quickAlarmInMinutes.
  ///
  /// In ko, this message translates to:
  /// **'{n}분 뒤'**
  String quickAlarmInMinutes(int n);

  /// No description provided for @quickAlarmInOneHour.
  ///
  /// In ko, this message translates to:
  /// **'1시간 뒤'**
  String get quickAlarmInOneHour;

  /// No description provided for @quickAlarmPickTime.
  ///
  /// In ko, this message translates to:
  /// **'시각 고르기'**
  String get quickAlarmPickTime;

  /// No description provided for @quickAlarmMinuteRow.
  ///
  /// In ko, this message translates to:
  /// **'분'**
  String get quickAlarmMinuteRow;

  /// No description provided for @quickAlarmMinute.
  ///
  /// In ko, this message translates to:
  /// **'{m}분'**
  String quickAlarmMinute(int m);

  /// No description provided for @quickAlarmOnTheHour.
  ///
  /// In ko, this message translates to:
  /// **'정각'**
  String get quickAlarmOnTheHour;

  /// No description provided for @quickAlarmOnce.
  ///
  /// In ko, this message translates to:
  /// **'한 번'**
  String get quickAlarmOnce;

  /// No description provided for @quickAlarmWeekdays.
  ///
  /// In ko, this message translates to:
  /// **'평일'**
  String get quickAlarmWeekdays;

  /// No description provided for @quickAlarmWeekend.
  ///
  /// In ko, this message translates to:
  /// **'주말'**
  String get quickAlarmWeekend;

  /// No description provided for @quickAlarmPickDays.
  ///
  /// In ko, this message translates to:
  /// **'요일 고르기'**
  String get quickAlarmPickDays;

  /// No description provided for @quickAlarmNeedTime.
  ///
  /// In ko, this message translates to:
  /// **'시각을 골라 주세요'**
  String get quickAlarmNeedTime;

  /// No description provided for @quickAlarmNeedDays.
  ///
  /// In ko, this message translates to:
  /// **'요일을 골라 주세요'**
  String get quickAlarmNeedDays;

  /// No description provided for @quickAlarmSave.
  ///
  /// In ko, this message translates to:
  /// **'맞추기'**
  String get quickAlarmSave;

  /// No description provided for @quickAlarmReplace.
  ///
  /// In ko, this message translates to:
  /// **'바꾸기'**
  String get quickAlarmReplace;

  /// No description provided for @quickAlarmSet.
  ///
  /// In ko, this message translates to:
  /// **'{when} {label} 알람을 맞췄어요'**
  String quickAlarmSet(String when, String label);

  /// No description provided for @quickAlarmExists.
  ///
  /// In ko, this message translates to:
  /// **'이미 맞춰 둔 알람이에요'**
  String get quickAlarmExists;

  /// No description provided for @quickAlarmRestoredOld.
  ///
  /// In ko, this message translates to:
  /// **'원래 알람으로 되돌렸어요'**
  String get quickAlarmRestoredOld;

  /// No description provided for @alarmTemplateWake.
  ///
  /// In ko, this message translates to:
  /// **'기상'**
  String get alarmTemplateWake;

  /// No description provided for @alarmTemplateMedicine.
  ///
  /// In ko, this message translates to:
  /// **'약 먹기'**
  String get alarmTemplateMedicine;

  /// No description provided for @alarmTemplateLeave.
  ///
  /// In ko, this message translates to:
  /// **'출발'**
  String get alarmTemplateLeave;

  /// No description provided for @alarmTemplateWater.
  ///
  /// In ko, this message translates to:
  /// **'물 마시기'**
  String get alarmTemplateWater;

  /// No description provided for @alarmTemplateWorkout.
  ///
  /// In ko, this message translates to:
  /// **'운동'**
  String get alarmTemplateWorkout;

  /// No description provided for @alarmTemplateStudy.
  ///
  /// In ko, this message translates to:
  /// **'공부'**
  String get alarmTemplateStudy;

  /// No description provided for @alarmTemplateMeeting.
  ///
  /// In ko, this message translates to:
  /// **'회의'**
  String get alarmTemplateMeeting;

  /// No description provided for @alarmTemplateOther.
  ///
  /// In ko, this message translates to:
  /// **'기타'**
  String get alarmTemplateOther;

  /// No description provided for @alarmMonthlyOn.
  ///
  /// In ko, this message translates to:
  /// **'매달 {day}일 {time}'**
  String alarmMonthlyOn(int day, String time);

  /// No description provided for @calEventMenu.
  ///
  /// In ko, this message translates to:
  /// **'일정 메뉴'**
  String get calEventMenu;

  /// No description provided for @calDeleteConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'일정 삭제'**
  String get calDeleteConfirmTitle;

  /// No description provided for @calDeleteConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'\'{title}\' 일정을 지울까요?'**
  String calDeleteConfirmBody(String title);

  /// No description provided for @calDeleted.
  ///
  /// In ko, this message translates to:
  /// **'일정을 지웠어요.'**
  String get calDeleted;

  /// No description provided for @calMoved.
  ///
  /// In ko, this message translates to:
  /// **'일정을 옮겼어요.'**
  String get calMoved;

  /// No description provided for @calMovedTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일로 옮겼어요.'**
  String get calMovedTomorrow;

  /// No description provided for @calCopyTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일 같은 시간에 하나 더'**
  String get calCopyTomorrow;

  /// No description provided for @calCopyNextWeek.
  ///
  /// In ko, this message translates to:
  /// **'다음 주 같은 시간에 하나 더'**
  String get calCopyNextWeek;

  /// No description provided for @calCopiedTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일 같은 시간에 하나 더 넣었어요.'**
  String get calCopiedTomorrow;

  /// No description provided for @calCopiedNextWeek.
  ///
  /// In ko, this message translates to:
  /// **'다음 주 같은 시간에 하나 더 넣었어요.'**
  String get calCopiedNextWeek;

  /// No description provided for @calWeekCopy.
  ///
  /// In ko, this message translates to:
  /// **'지난주 일정 가져오기'**
  String get calWeekCopy;

  /// No description provided for @calWeekCopyHint.
  ///
  /// In ko, this message translates to:
  /// **'{from} 일정을 {to}에 같은 요일·시각으로 넣어요.'**
  String calWeekCopyHint(String from, String to);

  /// No description provided for @calWeekCopyExists.
  ///
  /// In ko, this message translates to:
  /// **'이미 있어요'**
  String get calWeekCopyExists;

  /// No description provided for @calWeekCopySelectAll.
  ///
  /// In ko, this message translates to:
  /// **'모두 선택'**
  String get calWeekCopySelectAll;

  /// No description provided for @calWeekCopySelectNone.
  ///
  /// In ko, this message translates to:
  /// **'모두 해제'**
  String get calWeekCopySelectNone;

  /// No description provided for @calWeekCopySave.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 가져오기'**
  String calWeekCopySave(int count);

  /// No description provided for @calWeekCopyDone.
  ///
  /// In ko, this message translates to:
  /// **'일정 {count}개를 가져왔어요'**
  String calWeekCopyDone(int count);

  /// No description provided for @calWeekCopyUndone.
  ///
  /// In ko, this message translates to:
  /// **'일정 가져오기를 되돌렸어요'**
  String get calWeekCopyUndone;

  /// No description provided for @calWeekCopyNone.
  ///
  /// In ko, this message translates to:
  /// **'지난주에 가져올 일정이 없어요'**
  String get calWeekCopyNone;

  /// No description provided for @calWeekCopyAllThere.
  ///
  /// In ko, this message translates to:
  /// **'지난주 일정이 이미 다 있어요'**
  String get calWeekCopyAllThere;

  /// No description provided for @calDeviceSource.
  ///
  /// In ko, this message translates to:
  /// **'기기 캘린더'**
  String get calDeviceSource;

  /// No description provided for @calDeviceNote.
  ///
  /// In ko, this message translates to:
  /// **'기기 캘린더 일정이에요. 고치거나 지우려면 캘린더 앱에서 열어 주세요.'**
  String get calDeviceNote;

  /// No description provided for @calDeviceOpen.
  ///
  /// In ko, this message translates to:
  /// **'캘린더 앱에서 열기'**
  String get calDeviceOpen;

  /// No description provided for @calDeviceOpenFailed.
  ///
  /// In ko, this message translates to:
  /// **'캘린더 앱을 열 수 없어요.'**
  String get calDeviceOpenFailed;

  /// No description provided for @commonUndo.
  ///
  /// In ko, this message translates to:
  /// **'되돌리기'**
  String get commonUndo;

  /// No description provided for @expensesTitleOf.
  ///
  /// In ko, this message translates to:
  /// **'가계부 · {month}'**
  String expensesTitleOf(String month);

  /// No description provided for @tooltipScan.
  ///
  /// In ko, this message translates to:
  /// **'영수증 스캔'**
  String get tooltipScan;

  /// No description provided for @incomeLabel.
  ///
  /// In ko, this message translates to:
  /// **'수입'**
  String get incomeLabel;

  /// No description provided for @expenseLabel.
  ///
  /// In ko, this message translates to:
  /// **'지출'**
  String get expenseLabel;

  /// No description provided for @balanceLabel.
  ///
  /// In ko, this message translates to:
  /// **'잔액'**
  String get balanceLabel;

  /// No description provided for @categorySection.
  ///
  /// In ko, this message translates to:
  /// **'카테고리별 지출'**
  String get categorySection;

  /// No description provided for @expenseListSection.
  ///
  /// In ko, this message translates to:
  /// **'지출 내역'**
  String get expenseListSection;

  /// No description provided for @expensesEmpty.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 지출이 없어요.'**
  String get expensesEmpty;

  /// No description provided for @editExpense.
  ///
  /// In ko, this message translates to:
  /// **'지출 수정'**
  String get editExpense;

  /// No description provided for @merchantLabel.
  ///
  /// In ko, this message translates to:
  /// **'사용처'**
  String get merchantLabel;

  /// No description provided for @ocrUnsupported.
  ///
  /// In ko, this message translates to:
  /// **'이 기기에서는 영수증 스캔을 쓸 수 없어요.'**
  String get ocrUnsupported;

  /// No description provided for @ocrFailed.
  ///
  /// In ko, this message translates to:
  /// **'영수증 인식에 실패했어요.'**
  String get ocrFailed;

  /// No description provided for @ocrLanguagePackMissing.
  ///
  /// In ko, this message translates to:
  /// **'한국어 OCR 언어 팩이 없어요. 설정 > 시간 및 언어 > 언어 및 지역에서 한국어를 추가해 주세요.'**
  String get ocrLanguagePackMissing;

  /// No description provided for @ocrProcessed.
  ///
  /// In ko, this message translates to:
  /// **'영수증을 처리했어요.'**
  String get ocrProcessed;

  /// No description provided for @expenseSourceOcr.
  ///
  /// In ko, this message translates to:
  /// **'영수증 인식'**
  String get expenseSourceOcr;

  /// No description provided for @expenseSourcePayment.
  ///
  /// In ko, this message translates to:
  /// **'결제 알림'**
  String get expenseSourcePayment;

  /// No description provided for @paymentCapturedOne.
  ///
  /// In ko, this message translates to:
  /// **'결제 알림으로 {merchant} {amount}을 적었어요'**
  String paymentCapturedOne(String merchant, String amount);

  /// No description provided for @paymentCapturedMany.
  ///
  /// In ko, this message translates to:
  /// **'결제 알림으로 지출 {n}건을 적었어요'**
  String paymentCapturedMany(int n);

  /// No description provided for @paymentCapturedNotif.
  ///
  /// In ko, this message translates to:
  /// **'자동으로 적은 지출 {n}건'**
  String paymentCapturedNotif(int n);

  /// No description provided for @addExpenseTitle.
  ///
  /// In ko, this message translates to:
  /// **'지출 추가'**
  String get addExpenseTitle;

  /// No description provided for @amountRequired.
  ///
  /// In ko, this message translates to:
  /// **'금액 (필수)'**
  String get amountRequired;

  /// No description provided for @categoryHintExpense.
  ///
  /// In ko, this message translates to:
  /// **'분류 (예: 식비)'**
  String get categoryHintExpense;

  /// No description provided for @categoryLabel.
  ///
  /// In ko, this message translates to:
  /// **'분류'**
  String get categoryLabel;

  /// No description provided for @categoryCustom.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get categoryCustom;

  /// No description provided for @categoryCustomHint.
  ///
  /// In ko, this message translates to:
  /// **'분류 이름'**
  String get categoryCustomHint;

  /// No description provided for @recurringMonthlyExpense.
  ///
  /// In ko, this message translates to:
  /// **'매월 정기 지출'**
  String get recurringMonthlyExpense;

  /// No description provided for @recurDayLabel.
  ///
  /// In ko, this message translates to:
  /// **'매월 반복일 (1~31)'**
  String get recurDayLabel;

  /// No description provided for @invalidRecurDay.
  ///
  /// In ko, this message translates to:
  /// **'1~31 사이의 날짜를 입력해 주세요.'**
  String get invalidRecurDay;

  /// No description provided for @invalidAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액을 올바르게 입력해 주세요.'**
  String get invalidAmount;

  /// No description provided for @addIncomeTitle.
  ///
  /// In ko, this message translates to:
  /// **'수입 추가'**
  String get addIncomeTitle;

  /// No description provided for @categoryHintIncome.
  ///
  /// In ko, this message translates to:
  /// **'분류 (예: 월급)'**
  String get categoryHintIncome;

  /// No description provided for @editIncome.
  ///
  /// In ko, this message translates to:
  /// **'수입 수정'**
  String get editIncome;

  /// No description provided for @wonSuffix.
  ///
  /// In ko, this message translates to:
  /// **'원'**
  String get wonSuffix;

  /// No description provided for @moneyDeleteConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'내역 삭제'**
  String get moneyDeleteConfirmTitle;

  /// No description provided for @moneyDeleteConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'\'{label}\' {amount} 내역을 지울까요?'**
  String moneyDeleteConfirmBody(String label, String amount);

  /// No description provided for @incomeEditSavingNote.
  ///
  /// In ko, this message translates to:
  /// **'금액을 바꾸면 저축 목표에 넣은 {amount}도 다시 나눠요'**
  String incomeEditSavingNote(String amount);

  /// No description provided for @incomeSavingReallocated.
  ///
  /// In ko, this message translates to:
  /// **'저축 목표 배분을 {before}에서 {after}으로 바꿨어요'**
  String incomeSavingReallocated(String before, String after);

  /// No description provided for @moneyDeleteSavingNote.
  ///
  /// In ko, this message translates to:
  /// **'이 수입으로 저축 목표에 넣은 {amount}도 함께 빠져요.'**
  String moneyDeleteSavingNote(String amount);

  /// No description provided for @expenseDeleted.
  ///
  /// In ko, this message translates to:
  /// **'지출을 지웠어요.'**
  String get expenseDeleted;

  /// No description provided for @incomeDeleted.
  ///
  /// In ko, this message translates to:
  /// **'수입을 지웠어요.'**
  String get incomeDeleted;

  /// No description provided for @moneyRepeatToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘 다시 기록'**
  String get moneyRepeatToday;

  /// No description provided for @frequentMoneyTitle.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 기록'**
  String get frequentMoneyTitle;

  /// No description provided for @frequentMoneyHide.
  ///
  /// In ko, this message translates to:
  /// **'숨기기'**
  String get frequentMoneyHide;

  /// No description provided for @frequentMoneyMenuHint.
  ///
  /// In ko, this message translates to:
  /// **'묶음 만들기 · 숨기기'**
  String get frequentMoneyMenuHint;

  /// No description provided for @frequentMoneyLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 기록'**
  String get frequentMoneyLearnTitle;

  /// No description provided for @frequentMoneyLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'최근 두 달 동안 두 번 이상 적은 지출·수입을 가계부 위에 타일로 띄워요. 한 번 누르면 오늘 날짜로 기록해요.'**
  String get frequentMoneyLearnDesc;

  /// No description provided for @frequentMoneyFact.
  ///
  /// In ko, this message translates to:
  /// **'{label} {amount} · {count}번'**
  String frequentMoneyFact(String label, String amount, int count);

  /// No description provided for @routineLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'함께 적는 기록'**
  String get routineLearnTitle;

  /// No description provided for @routineLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'같은 날 두 시간 안에 같이 적는 지출이 30일 동안 사흘 이상 보이면, 한 번에 적는 묶음으로 둘지 물어봐요. 묶음은 \'자주 쓰는 기록\' 맨 앞에 보이고, 초기화해도 남아요.'**
  String get routineLearnDesc;

  /// No description provided for @routineAutoName.
  ///
  /// In ko, this message translates to:
  /// **'{slot, select, morning{아침 묶음} lunch{점심 묶음} afternoon{오후 묶음} evening{저녁 묶음} other{밤 묶음}}'**
  String routineAutoName(String slot);

  /// No description provided for @routineOffer.
  ///
  /// In ko, this message translates to:
  /// **'{slot, select, morning{아침마다} lunch{점심마다} afternoon{오후마다} evening{저녁마다} other{밤마다}} {items}을 같이 적으시네요. 한 번에 적는 묶음으로 둘까요?'**
  String routineOffer(String slot, String items);

  /// No description provided for @routineItemsTwo.
  ///
  /// In ko, this message translates to:
  /// **'{first}과 {second}'**
  String routineItemsTwo(String first, String second);

  /// No description provided for @routineItemsThree.
  ///
  /// In ko, this message translates to:
  /// **'{first}, {second}과 {third}'**
  String routineItemsThree(String first, String second, String third);

  /// No description provided for @routineOfferKeep.
  ///
  /// In ko, this message translates to:
  /// **'두기'**
  String get routineOfferKeep;

  /// No description provided for @routineOfferNo.
  ///
  /// In ko, this message translates to:
  /// **'아니요'**
  String get routineOfferNo;

  /// No description provided for @routineDeclined.
  ///
  /// In ko, this message translates to:
  /// **'이 묶음은 다시 묻지 않을게요'**
  String get routineDeclined;

  /// No description provided for @routineCreated.
  ///
  /// In ko, this message translates to:
  /// **'{name}{josa} 만들었어요'**
  String routineCreated(String name, String josa);

  /// No description provided for @routineTileSummary.
  ///
  /// In ko, this message translates to:
  /// **'{amount} · {count}건'**
  String routineTileSummary(String amount, int count);

  /// No description provided for @routineRecorded.
  ///
  /// In ko, this message translates to:
  /// **'{name} {count}건을 기록했어요'**
  String routineRecorded(String name, int count);

  /// No description provided for @routineMenuHint.
  ///
  /// In ko, this message translates to:
  /// **'이름 바꾸기 · 묶음 풀기'**
  String get routineMenuHint;

  /// No description provided for @routineRename.
  ///
  /// In ko, this message translates to:
  /// **'이름 바꾸기'**
  String get routineRename;

  /// No description provided for @routineNameLabel.
  ///
  /// In ko, this message translates to:
  /// **'묶음 이름'**
  String get routineNameLabel;

  /// No description provided for @routineUnbundle.
  ///
  /// In ko, this message translates to:
  /// **'묶음 풀기'**
  String get routineUnbundle;

  /// No description provided for @routineUnbundled.
  ///
  /// In ko, this message translates to:
  /// **'{name}{josa} 풀었어요'**
  String routineUnbundled(String name, String josa);

  /// No description provided for @routineMake.
  ///
  /// In ko, this message translates to:
  /// **'묶음 만들기'**
  String get routineMake;

  /// No description provided for @routineMakeHint.
  ///
  /// In ko, this message translates to:
  /// **'한 번에 적을 기록을 2~5개 골라요'**
  String get routineMakeHint;

  /// No description provided for @routineFact.
  ///
  /// In ko, this message translates to:
  /// **'{name}: {items}'**
  String routineFact(String name, String items);

  /// No description provided for @routineFactSeen.
  ///
  /// In ko, this message translates to:
  /// **'{slot, select, morning{아침마다} lunch{점심마다} afternoon{오후마다} evening{저녁마다} other{밤마다}} 같이 적어요: {items}'**
  String routineFactSeen(String slot, String items);

  /// No description provided for @recurringMonthlyIncome.
  ///
  /// In ko, this message translates to:
  /// **'매월 정기 수입'**
  String get recurringMonthlyIncome;

  /// No description provided for @recurringLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'매달 반복 찾기'**
  String get recurringLearnTitle;

  /// No description provided for @recurringLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'같은 돈이 매달 비슷한 날에 나가거나 들어오면 매달 반복으로 등록하자고 물어봐요.'**
  String get recurringLearnDesc;

  /// No description provided for @recurringSuggestExpense.
  ///
  /// In ko, this message translates to:
  /// **'{name} {amount}이 매달 {day}일쯤 나가요. 매달 반복으로 등록할까요?'**
  String recurringSuggestExpense(String name, String amount, int day);

  /// No description provided for @recurringSuggestIncome.
  ///
  /// In ko, this message translates to:
  /// **'{name} {amount}이 매달 {day}일쯤 들어와요. 매달 반복으로 등록할까요?'**
  String recurringSuggestIncome(String name, String amount, int day);

  /// No description provided for @recurringRegister.
  ///
  /// In ko, this message translates to:
  /// **'등록'**
  String get recurringRegister;

  /// No description provided for @recurringDecline.
  ///
  /// In ko, this message translates to:
  /// **'아니요'**
  String get recurringDecline;

  /// No description provided for @recurringRegistered.
  ///
  /// In ko, this message translates to:
  /// **'매달 {day}일 {name} {amount}을 반복으로 등록했어요'**
  String recurringRegistered(int day, String name, String amount);

  /// No description provided for @recurringRegisterUndone.
  ///
  /// In ko, this message translates to:
  /// **'반복 등록을 되돌렸어요'**
  String get recurringRegisterUndone;

  /// No description provided for @recurringDeclined.
  ///
  /// In ko, this message translates to:
  /// **'이 반복은 다시 묻지 않을게요'**
  String get recurringDeclined;

  /// No description provided for @recurringFactRegistered.
  ///
  /// In ko, this message translates to:
  /// **'매달 {day}일 {name} {amount} (등록함)'**
  String recurringFactRegistered(int day, String name, String amount);

  /// No description provided for @recurringFactSuggested.
  ///
  /// In ko, this message translates to:
  /// **'매달 {day}일쯤 {name} {amount} (물어보는 중)'**
  String recurringFactSuggested(int day, String name, String amount);

  /// No description provided for @recurringEventLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'매주 반복 일정 찾기'**
  String get recurringEventLearnTitle;

  /// No description provided for @recurringEventLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'같은 일정을 몇 주째 같은 요일·같은 시각에 넣으면 매주 반복으로 바꾸자고 물어봐요.'**
  String get recurringEventLearnDesc;

  /// No description provided for @recurringEventWhen.
  ///
  /// In ko, this message translates to:
  /// **'매주 {weekday} {time}'**
  String recurringEventWhen(String weekday, String time);

  /// No description provided for @recurringEventWhenAllDay.
  ///
  /// In ko, this message translates to:
  /// **'매주 {weekday}'**
  String recurringEventWhenAllDay(String weekday);

  /// No description provided for @recurringEventSuggest.
  ///
  /// In ko, this message translates to:
  /// **'{when} {title} — 매주 반복으로 바꿀까요?'**
  String recurringEventSuggest(String when, String title);

  /// No description provided for @recurringEventConvert.
  ///
  /// In ko, this message translates to:
  /// **'바꾸기'**
  String get recurringEventConvert;

  /// No description provided for @recurringEventConverted.
  ///
  /// In ko, this message translates to:
  /// **'{title} 일정을 {when} 반복으로 바꿨어요'**
  String recurringEventConverted(String title, String when);

  /// No description provided for @recurringEventConvertUndone.
  ///
  /// In ko, this message translates to:
  /// **'매주 반복을 되돌렸어요'**
  String get recurringEventConvertUndone;

  /// No description provided for @recurringEventDeclined.
  ///
  /// In ko, this message translates to:
  /// **'이 일정은 다시 묻지 않을게요'**
  String get recurringEventDeclined;

  /// No description provided for @recurringEventFactConverted.
  ///
  /// In ko, this message translates to:
  /// **'{when} {title} (반복으로 바꿈)'**
  String recurringEventFactConverted(String when, String title);

  /// No description provided for @recurringEventFactSuggested.
  ///
  /// In ko, this message translates to:
  /// **'{when} {title} (물어보는 중)'**
  String recurringEventFactSuggested(String when, String title);

  /// No description provided for @todayLabel.
  ///
  /// In ko, this message translates to:
  /// **'오늘'**
  String get todayLabel;

  /// No description provided for @yesterdayLabel.
  ///
  /// In ko, this message translates to:
  /// **'어제'**
  String get yesterdayLabel;

  /// No description provided for @dayBeforeYesterdayLabel.
  ///
  /// In ko, this message translates to:
  /// **'그제'**
  String get dayBeforeYesterdayLabel;

  /// No description provided for @tomorrowLabel.
  ///
  /// In ko, this message translates to:
  /// **'내일'**
  String get tomorrowLabel;

  /// No description provided for @dayAfterTomorrowLabel.
  ///
  /// In ko, this message translates to:
  /// **'모레'**
  String get dayAfterTomorrowLabel;

  /// No description provided for @dateHeaderMd.
  ///
  /// In ko, this message translates to:
  /// **'{m}월 {d}일'**
  String dateHeaderMd(int m, int d);

  /// No description provided for @vsLastMonth.
  ///
  /// In ko, this message translates to:
  /// **'지난달 대비 {n}원'**
  String vsLastMonth(int n);

  /// No description provided for @quickAdd10k.
  ///
  /// In ko, this message translates to:
  /// **'+1만'**
  String get quickAdd10k;

  /// No description provided for @quickAdd50k.
  ///
  /// In ko, this message translates to:
  /// **'+5만'**
  String get quickAdd50k;

  /// No description provided for @quickAdd100k.
  ///
  /// In ko, this message translates to:
  /// **'+10만'**
  String get quickAdd100k;

  /// No description provided for @quickEntry.
  ///
  /// In ko, this message translates to:
  /// **'간편 입력'**
  String get quickEntry;

  /// No description provided for @shortcutExpense.
  ///
  /// In ko, this message translates to:
  /// **'지출 기록'**
  String get shortcutExpense;

  /// No description provided for @shortcutEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정 추가'**
  String get shortcutEvent;

  /// No description provided for @shortcutSearch.
  ///
  /// In ko, this message translates to:
  /// **'검색'**
  String get shortcutSearch;

  /// No description provided for @quickExpenseTitle.
  ///
  /// In ko, this message translates to:
  /// **'어디에 썼나요?'**
  String get quickExpenseTitle;

  /// No description provided for @quickIncomeTitle.
  ///
  /// In ko, this message translates to:
  /// **'어디서 들어왔나요?'**
  String get quickIncomeTitle;

  /// No description provided for @quickEditCategories.
  ///
  /// In ko, this message translates to:
  /// **'분류 편집'**
  String get quickEditCategories;

  /// No description provided for @quickDetailEntry.
  ///
  /// In ko, this message translates to:
  /// **'자세히 입력'**
  String get quickDetailEntry;

  /// No description provided for @quickBackToCategories.
  ///
  /// In ko, this message translates to:
  /// **'분류 다시 고르기'**
  String get quickBackToCategories;

  /// No description provided for @quickChangeDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜 바꾸기'**
  String get quickChangeDate;

  /// No description provided for @quickPickDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜 고르기…'**
  String get quickPickDate;

  /// No description provided for @quickAmountLabel.
  ///
  /// In ko, this message translates to:
  /// **'금액 {amount}'**
  String quickAmountLabel(String amount);

  /// No description provided for @quickFrequentAmounts.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓴 금액'**
  String get quickFrequentAmounts;

  /// No description provided for @quickAddAmount.
  ///
  /// In ko, this message translates to:
  /// **'{amount} 더하기'**
  String quickAddAmount(String amount);

  /// No description provided for @quickMemoHintExpense.
  ///
  /// In ko, this message translates to:
  /// **'무엇에 썼나요? (선택)'**
  String get quickMemoHintExpense;

  /// No description provided for @quickMemoHintIncome.
  ///
  /// In ko, this message translates to:
  /// **'메모 (선택)'**
  String get quickMemoHintIncome;

  /// No description provided for @incomeMemoLabel.
  ///
  /// In ko, this message translates to:
  /// **'메모 (선택)'**
  String get incomeMemoLabel;

  /// No description provided for @quickBackspace.
  ///
  /// In ko, this message translates to:
  /// **'한 자리 지우기'**
  String get quickBackspace;

  /// No description provided for @quickClearAmount.
  ///
  /// In ko, this message translates to:
  /// **'모두 지우기'**
  String get quickClearAmount;

  /// No description provided for @quickSaveButton.
  ///
  /// In ko, this message translates to:
  /// **'{amount} 기록하기'**
  String quickSaveButton(String amount);

  /// No description provided for @quickEnterAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액을 입력해 주세요'**
  String get quickEnterAmount;

  /// No description provided for @quickSaved.
  ///
  /// In ko, this message translates to:
  /// **'{label} {amount}을 기록했어요'**
  String quickSaved(String label, String amount);

  /// No description provided for @quickVisibleSection.
  ///
  /// In ko, this message translates to:
  /// **'보이는 분류'**
  String get quickVisibleSection;

  /// No description provided for @quickVisibleHint.
  ///
  /// In ko, this message translates to:
  /// **'끌어서 순서를 바꿀 수 있어요'**
  String get quickVisibleHint;

  /// No description provided for @quickAutoOrder.
  ///
  /// In ko, this message translates to:
  /// **'쓰는 시간에 맞춰 첫 줄 자동 정렬'**
  String get quickAutoOrder;

  /// No description provided for @quickAutoOrderHint.
  ///
  /// In ko, this message translates to:
  /// **'첫 줄 네 칸 안에서, 지금 시간에 자주 쓰는 분류를 앞에 둬요'**
  String get quickAutoOrderHint;

  /// No description provided for @quickAddSection.
  ///
  /// In ko, this message translates to:
  /// **'분류 더하기'**
  String get quickAddSection;

  /// No description provided for @quickAddHint.
  ///
  /// In ko, this message translates to:
  /// **'누르면 보이는 분류 끝에 더하고, 다시 누르면 빼요'**
  String get quickAddHint;

  /// No description provided for @quickResetDefaults.
  ///
  /// In ko, this message translates to:
  /// **'기본으로 되돌리기'**
  String get quickResetDefaults;

  /// No description provided for @quickRemoveCategory.
  ///
  /// In ko, this message translates to:
  /// **'{label} 빼기'**
  String quickRemoveCategory(String label);

  /// No description provided for @quickReorder.
  ///
  /// In ko, this message translates to:
  /// **'{label} 순서 바꾸기'**
  String quickReorder(String label);

  /// No description provided for @quickMoveUp.
  ///
  /// In ko, this message translates to:
  /// **'위로 옮기기'**
  String get quickMoveUp;

  /// No description provided for @quickMoveDown.
  ///
  /// In ko, this message translates to:
  /// **'아래로 옮기기'**
  String get quickMoveDown;

  /// No description provided for @quickKeepOne.
  ///
  /// In ko, this message translates to:
  /// **'분류는 하나 이상 남겨야 해요'**
  String get quickKeepOne;

  /// No description provided for @quickGroupFood.
  ///
  /// In ko, this message translates to:
  /// **'식생활'**
  String get quickGroupFood;

  /// No description provided for @quickGroupTransport.
  ///
  /// In ko, this message translates to:
  /// **'교통·차량'**
  String get quickGroupTransport;

  /// No description provided for @quickGroupShopping.
  ///
  /// In ko, this message translates to:
  /// **'쇼핑'**
  String get quickGroupShopping;

  /// No description provided for @quickGroupHome.
  ///
  /// In ko, this message translates to:
  /// **'주거·통신'**
  String get quickGroupHome;

  /// No description provided for @quickGroupHealth.
  ///
  /// In ko, this message translates to:
  /// **'건강'**
  String get quickGroupHealth;

  /// No description provided for @quickGroupLeisure.
  ///
  /// In ko, this message translates to:
  /// **'여가'**
  String get quickGroupLeisure;

  /// No description provided for @quickGroupEducation.
  ///
  /// In ko, this message translates to:
  /// **'교육'**
  String get quickGroupEducation;

  /// No description provided for @quickGroupRelations.
  ///
  /// In ko, this message translates to:
  /// **'관계'**
  String get quickGroupRelations;

  /// No description provided for @quickGroupWork.
  ///
  /// In ko, this message translates to:
  /// **'근로'**
  String get quickGroupWork;

  /// No description provided for @quickGroupGifts.
  ///
  /// In ko, this message translates to:
  /// **'용돈·선물'**
  String get quickGroupGifts;

  /// No description provided for @quickGroupFinance.
  ///
  /// In ko, this message translates to:
  /// **'금융'**
  String get quickGroupFinance;

  /// No description provided for @quickOrderLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'간편 입력 분류 순서'**
  String get quickOrderLearnTitle;

  /// No description provided for @quickOrderLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'지금 시간에 자주 쓰는 분류를 간편 입력 첫 줄 앞에 둬요'**
  String get quickOrderLearnDesc;

  /// No description provided for @quickOrderSlotMorning.
  ///
  /// In ko, this message translates to:
  /// **'아침'**
  String get quickOrderSlotMorning;

  /// No description provided for @quickOrderSlotLunch.
  ///
  /// In ko, this message translates to:
  /// **'점심'**
  String get quickOrderSlotLunch;

  /// No description provided for @quickOrderSlotAfternoon.
  ///
  /// In ko, this message translates to:
  /// **'오후'**
  String get quickOrderSlotAfternoon;

  /// No description provided for @quickOrderSlotEvening.
  ///
  /// In ko, this message translates to:
  /// **'저녁'**
  String get quickOrderSlotEvening;

  /// No description provided for @quickOrderSlotNight.
  ///
  /// In ko, this message translates to:
  /// **'밤'**
  String get quickOrderSlotNight;

  /// No description provided for @quickOrderWeekdays.
  ///
  /// In ko, this message translates to:
  /// **'평일'**
  String get quickOrderWeekdays;

  /// No description provided for @quickOrderWeekends.
  ///
  /// In ko, this message translates to:
  /// **'주말'**
  String get quickOrderWeekends;

  /// No description provided for @quickOrderSlotPair.
  ///
  /// In ko, this message translates to:
  /// **'{slots}에는 {category}'**
  String quickOrderSlotPair(String slots, String category);

  /// No description provided for @quickOrderFact.
  ///
  /// In ko, this message translates to:
  /// **'{days} {pairs} 첫 줄 앞에 둬요'**
  String quickOrderFact(String days, String pairs);

  /// No description provided for @quickOrderFactIncome.
  ///
  /// In ko, this message translates to:
  /// **'수입은 {days} {pairs} 첫 줄 앞에 둬요'**
  String quickOrderFactIncome(String days, String pairs);

  /// No description provided for @amountStepsLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'금액 버튼'**
  String get amountStepsLearnTitle;

  /// No description provided for @amountStepsLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'분류마다 자주 쓰는 금액에 맞춰 간편 입력의 금액 버튼을 바꿔요'**
  String get amountStepsLearnDesc;

  /// No description provided for @amountStepsFact.
  ///
  /// In ko, this message translates to:
  /// **'{category} 보통 {amount}, 금액 버튼은 {steps}'**
  String amountStepsFact(String category, String amount, String steps);

  /// No description provided for @memoSuggestLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'메모 자동 완성'**
  String get memoSuggestLearnTitle;

  /// No description provided for @memoSuggestLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'분류마다 자주 쓰는 메모를 간편 입력 메모 칸 아래에 보여 줘요'**
  String get memoSuggestLearnDesc;

  /// No description provided for @memoSuggestFactExpense.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 {category}: {memos}'**
  String memoSuggestFactExpense(String category, String memos);

  /// No description provided for @memoSuggestFactIncome.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 {category} 메모: {memos}'**
  String memoSuggestFactIncome(String category, String memos);

  /// No description provided for @budgetSectionTitle.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 예산'**
  String get budgetSectionTitle;

  /// No description provided for @budgetSetCta.
  ///
  /// In ko, this message translates to:
  /// **'예산 설정하기'**
  String get budgetSetCta;

  /// No description provided for @budgetOverLabel.
  ///
  /// In ko, this message translates to:
  /// **'예산 초과'**
  String get budgetOverLabel;

  /// No description provided for @budgetEditTitle.
  ///
  /// In ko, this message translates to:
  /// **'예산 설정'**
  String get budgetEditTitle;

  /// No description provided for @budgetOverallLabel.
  ///
  /// In ko, this message translates to:
  /// **'전체 월 예산'**
  String get budgetOverallLabel;

  /// No description provided for @budgetCategorySection.
  ///
  /// In ko, this message translates to:
  /// **'카테고리별 예산'**
  String get budgetCategorySection;

  /// No description provided for @budgetAddCategory.
  ///
  /// In ko, this message translates to:
  /// **'카테고리 예산 추가'**
  String get budgetAddCategory;

  /// No description provided for @budgetRemaining.
  ///
  /// In ko, this message translates to:
  /// **'{n}원 남음'**
  String budgetRemaining(int n);

  /// No description provided for @widgetTasksLeft.
  ///
  /// In ko, this message translates to:
  /// **'오늘 할 일 {n}개 남음'**
  String widgetTasksLeft(int n);

  /// No description provided for @widgetAllDone.
  ///
  /// In ko, this message translates to:
  /// **'오늘 몫 끝!'**
  String get widgetAllDone;

  /// No description provided for @widgetMoneyLabel.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 지출'**
  String get widgetMoneyLabel;

  /// No description provided for @widgetPercent.
  ///
  /// In ko, this message translates to:
  /// **'{n}%'**
  String widgetPercent(int n);

  /// No description provided for @widgetSpentWithBudget.
  ///
  /// In ko, this message translates to:
  /// **'{spent}원 / 예산 {budget}원'**
  String widgetSpentWithBudget(int spent, int budget);

  /// No description provided for @widgetQuickMore.
  ///
  /// In ko, this message translates to:
  /// **'더보기'**
  String get widgetQuickMore;

  /// No description provided for @widgetQuickDesc.
  ///
  /// In ko, this message translates to:
  /// **'{category} 지출 기록'**
  String widgetQuickDesc(String category);

  /// No description provided for @monthlyTrendSection.
  ///
  /// In ko, this message translates to:
  /// **'월별 추이'**
  String get monthlyTrendSection;

  /// No description provided for @searchTitle.
  ///
  /// In ko, this message translates to:
  /// **'검색'**
  String get searchTitle;

  /// No description provided for @searchHint.
  ///
  /// In ko, this message translates to:
  /// **'일정·지출·목표 검색'**
  String get searchHint;

  /// No description provided for @searchEmptySub.
  ///
  /// In ko, this message translates to:
  /// **'일정·지출·수입·목표·할 일을 단어 일부로 찾아보세요.'**
  String get searchEmptySub;

  /// No description provided for @kindEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get kindEvent;

  /// No description provided for @kindExpense.
  ///
  /// In ko, this message translates to:
  /// **'지출'**
  String get kindExpense;

  /// No description provided for @kindIncome.
  ///
  /// In ko, this message translates to:
  /// **'수입'**
  String get kindIncome;

  /// No description provided for @kindGoal.
  ///
  /// In ko, this message translates to:
  /// **'목표'**
  String get kindGoal;

  /// No description provided for @kindTask.
  ///
  /// In ko, this message translates to:
  /// **'할 일'**
  String get kindTask;

  /// No description provided for @kindAlarm.
  ///
  /// In ko, this message translates to:
  /// **'알람'**
  String get kindAlarm;

  /// No description provided for @quickKindBarLabel.
  ///
  /// In ko, this message translates to:
  /// **'간편 입력 종류 고르기'**
  String get quickKindBarLabel;

  /// No description provided for @searchFilterAll.
  ///
  /// In ko, this message translates to:
  /// **'전체'**
  String get searchFilterAll;

  /// 검색 종류 칩과 묶음 머리의 이름과 건수. count 는 '12' 나 '50+'.
  ///
  /// In ko, this message translates to:
  /// **'{label} {count}'**
  String searchCount(String label, String count);

  /// 검색 결과의 일정 날짜와 시각('10월 21일 (수) 오후 3:00').
  ///
  /// In ko, this message translates to:
  /// **'{date} {time}'**
  String searchDateTime(String date, String time);

  /// No description provided for @searchClear.
  ///
  /// In ko, this message translates to:
  /// **'검색어 지우기'**
  String get searchClear;

  /// No description provided for @searchNoResultTitle.
  ///
  /// In ko, this message translates to:
  /// **'찾은 기록이 없어요'**
  String get searchNoResultTitle;

  /// No description provided for @searchNoResultSub.
  ///
  /// In ko, this message translates to:
  /// **'단어 일부만 넣거나 다른 말로 찾아보세요.'**
  String get searchNoResultSub;

  /// No description provided for @searchRecentTitle.
  ///
  /// In ko, this message translates to:
  /// **'최근 검색'**
  String get searchRecentTitle;

  /// No description provided for @searchRecentClearAll.
  ///
  /// In ko, this message translates to:
  /// **'모두 지우기'**
  String get searchRecentClearAll;

  /// No description provided for @searchRecentRemove.
  ///
  /// In ko, this message translates to:
  /// **'\'{query}\' 지우기'**
  String searchRecentRemove(String query);

  /// No description provided for @searchItemGone.
  ///
  /// In ko, this message translates to:
  /// **'이 기록을 찾지 못했어요. 이미 지웠을 수 있어요.'**
  String get searchItemGone;

  /// No description provided for @rewardsTitle.
  ///
  /// In ko, this message translates to:
  /// **'보상'**
  String get rewardsTitle;

  /// No description provided for @xpStat.
  ///
  /// In ko, this message translates to:
  /// **'태스크 {a}개 · 목표 {b}개 달성'**
  String xpStat(int a, int b);

  /// No description provided for @badgesSection.
  ///
  /// In ko, this message translates to:
  /// **'배지'**
  String get badgesSection;

  /// No description provided for @badgeUnlocked.
  ///
  /// In ko, this message translates to:
  /// **'획득'**
  String get badgeUnlocked;

  /// No description provided for @badgeLocked.
  ///
  /// In ko, this message translates to:
  /// **'미획득'**
  String get badgeLocked;

  /// No description provided for @badgeFirstTask.
  ///
  /// In ko, this message translates to:
  /// **'첫 태스크 완료'**
  String get badgeFirstTask;

  /// No description provided for @badgeTenTasks.
  ///
  /// In ko, this message translates to:
  /// **'태스크 10개 완료'**
  String get badgeTenTasks;

  /// No description provided for @badgeFirstGoal.
  ///
  /// In ko, this message translates to:
  /// **'첫 목표 달성'**
  String get badgeFirstGoal;

  /// No description provided for @nudgeTitle.
  ///
  /// In ko, this message translates to:
  /// **'알림'**
  String get nudgeTitle;

  /// No description provided for @markAllRead.
  ///
  /// In ko, this message translates to:
  /// **'모두 읽음'**
  String get markAllRead;

  /// No description provided for @nudgeEmptyTitle.
  ///
  /// In ko, this message translates to:
  /// **'받은 알림이 없어요'**
  String get nudgeEmptyTitle;

  /// No description provided for @nudgeEmptySub.
  ///
  /// In ko, this message translates to:
  /// **'목표를 며칠 미뤄 두면 코치가 살짝 알려 줘요.'**
  String get nudgeEmptySub;

  /// No description provided for @moodTrendTitle.
  ///
  /// In ko, this message translates to:
  /// **'무드 추이'**
  String get moodTrendTitle;

  /// No description provided for @moodEmptyTitle.
  ///
  /// In ko, this message translates to:
  /// **'아직 기분 기록이 부족해요'**
  String get moodEmptyTitle;

  /// 무드 추이 빈 화면의 부제(제목은 moodEmptyTitle).
  ///
  /// In ko, this message translates to:
  /// **'기분을 2번 이상 기록하면 추이를 보여 드려요.'**
  String get moodNeedMore;

  /// No description provided for @archiveTitle.
  ///
  /// In ko, this message translates to:
  /// **'완료·포기한 목표'**
  String get archiveTitle;

  /// No description provided for @archiveEmptyTitle.
  ///
  /// In ko, this message translates to:
  /// **'아카이브가 비어 있어요'**
  String get archiveEmptyTitle;

  /// No description provided for @archiveEmptySub.
  ///
  /// In ko, this message translates to:
  /// **'완료하거나 포기한 목표가 여기 모여요.'**
  String get archiveEmptySub;

  /// No description provided for @statusNotStarted.
  ///
  /// In ko, this message translates to:
  /// **'시작 전'**
  String get statusNotStarted;

  /// No description provided for @statusActive.
  ///
  /// In ko, this message translates to:
  /// **'진행 중'**
  String get statusActive;

  /// No description provided for @statusCompleted.
  ///
  /// In ko, this message translates to:
  /// **'완료'**
  String get statusCompleted;

  /// No description provided for @statusAbandoned.
  ///
  /// In ko, this message translates to:
  /// **'포기'**
  String get statusAbandoned;

  /// No description provided for @savingAllocTitle.
  ///
  /// In ko, this message translates to:
  /// **'저축 배분 설정'**
  String get savingAllocTitle;

  /// No description provided for @stratWaterfall.
  ///
  /// In ko, this message translates to:
  /// **'우선순위(워터폴)'**
  String get stratWaterfall;

  /// No description provided for @stratRatio.
  ///
  /// In ko, this message translates to:
  /// **'비율'**
  String get stratRatio;

  /// No description provided for @stratEven.
  ///
  /// In ko, this message translates to:
  /// **'균등'**
  String get stratEven;

  /// No description provided for @stratManual.
  ///
  /// In ko, this message translates to:
  /// **'수동'**
  String get stratManual;

  /// No description provided for @allocNoGoals.
  ///
  /// In ko, this message translates to:
  /// **'최상위 저축 목표가 없어요.'**
  String get allocNoGoals;

  /// No description provided for @allocEvenDesc.
  ///
  /// In ko, this message translates to:
  /// **'수입을 진행 중인 저축 목표에 똑같이 나눠요.'**
  String get allocEvenDesc;

  /// No description provided for @allocManualDesc.
  ///
  /// In ko, this message translates to:
  /// **'자동으로 나누지 않고, 목표 상세에서 직접 입금해요.'**
  String get allocManualDesc;

  /// No description provided for @weightLabel.
  ///
  /// In ko, this message translates to:
  /// **'가중치'**
  String get weightLabel;

  /// No description provided for @addGoalTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표 추가'**
  String get addGoalTitle;

  /// No description provided for @typePrefix.
  ///
  /// In ko, this message translates to:
  /// **'유형: '**
  String get typePrefix;

  /// No description provided for @deadlineBtn.
  ///
  /// In ko, this message translates to:
  /// **'마감일'**
  String get deadlineBtn;

  /// No description provided for @enterGoalTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표 제목을 입력해 주세요.'**
  String get enterGoalTitle;

  /// No description provided for @enterTargetAmount.
  ///
  /// In ko, this message translates to:
  /// **'저축 목표는 목표 금액을 입력해 주세요.'**
  String get enterTargetAmount;

  /// No description provided for @overdueBannerN.
  ///
  /// In ko, this message translates to:
  /// **'밀린 태스크 {n}개'**
  String overdueBannerN(int n);

  /// No description provided for @doneMsg.
  ///
  /// In ko, this message translates to:
  /// **'처리했어요!'**
  String get doneMsg;

  /// No description provided for @failMsg.
  ///
  /// In ko, this message translates to:
  /// **'처리에 실패했어요.'**
  String get failMsg;

  /// No description provided for @errorMsg.
  ///
  /// In ko, this message translates to:
  /// **'오류가 발생했어요. 다시 시도해 주세요.'**
  String get errorMsg;

  /// No description provided for @ampmRegisteredAm.
  ///
  /// In ko, this message translates to:
  /// **'{hour}시를 오전으로 등록했어요'**
  String ampmRegisteredAm(int hour);

  /// No description provided for @ampmRegisteredPm.
  ///
  /// In ko, this message translates to:
  /// **'{hour}시를 오후로 등록했어요'**
  String ampmRegisteredPm(int hour);

  /// No description provided for @ampmToAm.
  ///
  /// In ko, this message translates to:
  /// **'오전으로'**
  String get ampmToAm;

  /// No description provided for @ampmToPm.
  ///
  /// In ko, this message translates to:
  /// **'오후로'**
  String get ampmToPm;

  /// No description provided for @fixHint.
  ///
  /// In ko, this message translates to:
  /// **'방금 저장한 것 고치기'**
  String get fixHint;

  /// No description provided for @fixToToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘로'**
  String get fixToToday;

  /// No description provided for @fixToYesterday.
  ///
  /// In ko, this message translates to:
  /// **'어제로'**
  String get fixToYesterday;

  /// No description provided for @fixToTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일로'**
  String get fixToTomorrow;

  /// No description provided for @fixMovedToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘로 옮겼어요'**
  String get fixMovedToday;

  /// No description provided for @fixMovedYesterday.
  ///
  /// In ko, this message translates to:
  /// **'어제로 옮겼어요'**
  String get fixMovedYesterday;

  /// No description provided for @fixMovedTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일로 옮겼어요'**
  String get fixMovedTomorrow;

  /// No description provided for @fixClearEnd.
  ///
  /// In ko, this message translates to:
  /// **'끝 시각 빼기'**
  String get fixClearEnd;

  /// No description provided for @fixEndCleared.
  ///
  /// In ko, this message translates to:
  /// **'끝 시각을 뺐어요'**
  String get fixEndCleared;

  /// No description provided for @fixCategory.
  ///
  /// In ko, this message translates to:
  /// **'분류: {category}'**
  String fixCategory(String category);

  /// No description provided for @fixCategoryChanged.
  ///
  /// In ko, this message translates to:
  /// **'분류를 {category}{particle} 바꿨어요'**
  String fixCategoryChanged(String category, String particle);

  /// No description provided for @ampmChanged.
  ///
  /// In ko, this message translates to:
  /// **'{time}{particle} 바꿨어요'**
  String ampmChanged(String time, String particle);

  /// No description provided for @learnAmpmTitle.
  ///
  /// In ko, this message translates to:
  /// **'오전·오후 고르기'**
  String get learnAmpmTitle;

  /// No description provided for @learnAmpmDesc.
  ///
  /// In ko, this message translates to:
  /// **'결과 알림에서 오전·오후를 고친 시각은 다음부터 고친 쪽으로 넣어요. 문장에 오전·오후를 말하면 그대로 따라요'**
  String get learnAmpmDesc;

  /// No description provided for @learnAmpmFact.
  ///
  /// In ko, this message translates to:
  /// **'{hour}시는 {when} 봐요'**
  String learnAmpmFact(int hour, String when);

  /// No description provided for @learnAmpmDawn.
  ///
  /// In ko, this message translates to:
  /// **'새벽으로'**
  String get learnAmpmDawn;

  /// No description provided for @learnAmpmMorning.
  ///
  /// In ko, this message translates to:
  /// **'아침으로'**
  String get learnAmpmMorning;

  /// No description provided for @learnAmpmForenoon.
  ///
  /// In ko, this message translates to:
  /// **'오전으로'**
  String get learnAmpmForenoon;

  /// No description provided for @learnAmpmNoon.
  ///
  /// In ko, this message translates to:
  /// **'낮으로'**
  String get learnAmpmNoon;

  /// No description provided for @learnAmpmAfternoon.
  ///
  /// In ko, this message translates to:
  /// **'오후로'**
  String get learnAmpmAfternoon;

  /// No description provided for @learnAmpmEvening.
  ///
  /// In ko, this message translates to:
  /// **'저녁으로'**
  String get learnAmpmEvening;

  /// No description provided for @learnAmpmNight.
  ///
  /// In ko, this message translates to:
  /// **'밤으로'**
  String get learnAmpmNight;

  /// No description provided for @offlineDone.
  ///
  /// In ko, this message translates to:
  /// **'오프라인으로 처리했어요.'**
  String get offlineDone;

  /// No description provided for @resEditedEvent.
  ///
  /// In ko, this message translates to:
  /// **'{title} 일정을 바꿨어요 · {when}'**
  String resEditedEvent(String title, String when);

  /// No description provided for @resEditedExpense.
  ///
  /// In ko, this message translates to:
  /// **'{label} 지출을 바꿨어요 · {when} {amount}'**
  String resEditedExpense(String label, String when, String amount);

  /// No description provided for @resEditedIncome.
  ///
  /// In ko, this message translates to:
  /// **'{label} 수입을 바꿨어요 · {amount}'**
  String resEditedIncome(String label, String amount);

  /// No description provided for @resEditedAlarm.
  ///
  /// In ko, this message translates to:
  /// **'알람을 바꿨어요 · {when}'**
  String resEditedAlarm(String when);

  /// No description provided for @resEditedAlarmLabeled.
  ///
  /// In ko, this message translates to:
  /// **'\'{label}\' 알람을 바꿨어요 · {when}'**
  String resEditedAlarmLabeled(String label, String when);

  /// No description provided for @resDeletedEvent.
  ///
  /// In ko, this message translates to:
  /// **'{when} {title} 일정을 지웠어요'**
  String resDeletedEvent(String when, String title);

  /// No description provided for @resDeletedExpense.
  ///
  /// In ko, this message translates to:
  /// **'{when} {label} {amount} 지출을 지웠어요'**
  String resDeletedExpense(String when, String label, String amount);

  /// No description provided for @resDeletedIncome.
  ///
  /// In ko, this message translates to:
  /// **'{label} {amount} 수입을 지웠어요'**
  String resDeletedIncome(String label, String amount);

  /// No description provided for @resDeletedAlarm.
  ///
  /// In ko, this message translates to:
  /// **'{when} 알람을 껐어요'**
  String resDeletedAlarm(String when);

  /// No description provided for @resDeletedAlarmLabeled.
  ///
  /// In ko, this message translates to:
  /// **'{when} \'{label}\' 알람을 껐어요'**
  String resDeletedAlarmLabeled(String when, String label);

  /// No description provided for @resEditedShort.
  ///
  /// In ko, this message translates to:
  /// **'{title} 바꿈'**
  String resEditedShort(String title);

  /// No description provided for @resDeletedShort.
  ///
  /// In ko, this message translates to:
  /// **'{title} 지움'**
  String resDeletedShort(String title);

  /// No description provided for @resUndoneShort.
  ///
  /// In ko, this message translates to:
  /// **'{title} 되돌림'**
  String resUndoneShort(String title);

  /// No description provided for @editKindEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get editKindEvent;

  /// No description provided for @editKindExpense.
  ///
  /// In ko, this message translates to:
  /// **'지출'**
  String get editKindExpense;

  /// No description provided for @editKindIncome.
  ///
  /// In ko, this message translates to:
  /// **'수입'**
  String get editKindIncome;

  /// No description provided for @editKindAlarm.
  ///
  /// In ko, this message translates to:
  /// **'알람'**
  String get editKindAlarm;

  /// No description provided for @editNotFound.
  ///
  /// In ko, this message translates to:
  /// **'\'{hint}\'에 맞는 {kind}을 찾지 못해 아무것도 바꾸지 않았어요'**
  String editNotFound(String hint, String kind);

  /// No description provided for @editNotFoundNoHint.
  ///
  /// In ko, this message translates to:
  /// **'바꿀 {kind}을 찾지 못해 아무것도 바꾸지 않았어요'**
  String editNotFoundNoHint(String kind);

  /// No description provided for @editNotChosen.
  ///
  /// In ko, this message translates to:
  /// **'고르지 않아 아무것도 바꾸지 않았어요'**
  String get editNotChosen;

  /// No description provided for @editNoChange.
  ///
  /// In ko, this message translates to:
  /// **'무엇으로 바꿀지 알아듣지 못해 그대로 두었어요'**
  String get editNoChange;

  /// No description provided for @editNothingToUndo.
  ///
  /// In ko, this message translates to:
  /// **'되돌릴 방금 입력이 없어요'**
  String get editNothingToUndo;

  /// No description provided for @editChooseTitle.
  ///
  /// In ko, this message translates to:
  /// **'어느 {kind}을 바꿀까요?'**
  String editChooseTitle(String kind);

  /// No description provided for @deleteChooseTitle.
  ///
  /// In ko, this message translates to:
  /// **'어느 {kind}을 지울까요?'**
  String deleteChooseTitle(String kind);

  /// No description provided for @offlineFail.
  ///
  /// In ko, this message translates to:
  /// **'오프라인이라 이해하지 못했어요. 금액·시간을 넣어 다시 입력하거나, 각 탭의 + 버튼을 이용해 주세요.'**
  String get offlineFail;

  /// No description provided for @offlineFallbackDone.
  ///
  /// In ko, this message translates to:
  /// **'서버에 닿지 못해 기기에서 처리했어요.'**
  String get offlineFallbackDone;

  /// No description provided for @gateFallbackDone.
  ///
  /// In ko, this message translates to:
  /// **'서버 사용 한도를 넘어 기기에서 처리했어요.'**
  String get gateFallbackDone;

  /// No description provided for @spendLegendLess.
  ///
  /// In ko, this message translates to:
  /// **'적게'**
  String get spendLegendLess;

  /// No description provided for @spendLegendMore.
  ///
  /// In ko, this message translates to:
  /// **'많이'**
  String get spendLegendMore;

  /// No description provided for @resCalendar.
  ///
  /// In ko, this message translates to:
  /// **'{when} {title} 일정을 넣었어요'**
  String resCalendar(String when, String title);

  /// No description provided for @resCalendarUsualLength.
  ///
  /// In ko, this message translates to:
  /// **'{when} {title} 일정을 평소처럼 {length}으로 넣었어요'**
  String resCalendarUsualLength(String when, String title, String length);

  /// No description provided for @resUsualLengthShort.
  ///
  /// In ko, this message translates to:
  /// **'평소처럼 {length}'**
  String resUsualLengthShort(String length);

  /// No description provided for @evOpen.
  ///
  /// In ko, this message translates to:
  /// **'근거 보기'**
  String get evOpen;

  /// No description provided for @evOpenHint.
  ///
  /// In ko, this message translates to:
  /// **'저장한 값이 어디서 왔는지 보기'**
  String get evOpenHint;

  /// No description provided for @evTitle.
  ///
  /// In ko, this message translates to:
  /// **'어떻게 이해했나요'**
  String get evTitle;

  /// No description provided for @evTagline.
  ///
  /// In ko, this message translates to:
  /// **'언어 모델은 해석만 하고, 저장한 값은 앱이 하나하나 확인해요.'**
  String get evTagline;

  /// No description provided for @evOriginServer.
  ///
  /// In ko, this message translates to:
  /// **'서버의 언어 모델이 읽고, 날짜·시각은 앱이 이 기기에서 다시 계산했어요'**
  String get evOriginServer;

  /// No description provided for @evOriginDeviceModel.
  ///
  /// In ko, this message translates to:
  /// **'기기 안의 언어 모델이 읽고, 날짜·시각·금액은 앱이 계산했어요'**
  String get evOriginDeviceModel;

  /// No description provided for @evOriginDeviceRules.
  ///
  /// In ko, this message translates to:
  /// **'언어 모델 없이 이 기기의 규칙으로 읽었어요'**
  String get evOriginDeviceRules;

  /// No description provided for @evTypedAs.
  ///
  /// In ko, this message translates to:
  /// **'입력한 문장 \"{typed}\"을(를) 띄어쓰기·줄임말·오타를 펴서 이렇게 읽었어요'**
  String evTypedAs(String typed);

  /// No description provided for @evOriginPhoto.
  ///
  /// In ko, this message translates to:
  /// **'사진에서 읽은 글자를 서버가 해석했어요'**
  String get evOriginPhoto;

  /// No description provided for @evSentence.
  ///
  /// In ko, this message translates to:
  /// **'문장'**
  String get evSentence;

  /// No description provided for @evSentencePhoto.
  ///
  /// In ko, this message translates to:
  /// **'사진에서 읽은 글자'**
  String get evSentencePhoto;

  /// No description provided for @evSaved.
  ///
  /// In ko, this message translates to:
  /// **'저장한 것'**
  String get evSaved;

  /// No description provided for @evNothingSaved.
  ///
  /// In ko, this message translates to:
  /// **'저장한 것이 없어요'**
  String get evNothingSaved;

  /// No description provided for @evChanges.
  ///
  /// In ko, this message translates to:
  /// **'문장에 맞춰 바로잡은 것'**
  String get evChanges;

  /// No description provided for @evNoChanges.
  ///
  /// In ko, this message translates to:
  /// **'바로잡은 것 없이 문장 그대로 저장했어요.'**
  String get evNoChanges;

  /// No description provided for @evSpanDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜'**
  String get evSpanDate;

  /// No description provided for @evSpanTime.
  ///
  /// In ko, this message translates to:
  /// **'시각'**
  String get evSpanTime;

  /// No description provided for @evSpanAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액'**
  String get evSpanAmount;

  /// No description provided for @evSpanWhat.
  ///
  /// In ko, this message translates to:
  /// **'무엇'**
  String get evSpanWhat;

  /// No description provided for @evSpanRepeat.
  ///
  /// In ko, this message translates to:
  /// **'반복'**
  String get evSpanRepeat;

  /// No description provided for @evSpanCue.
  ///
  /// In ko, this message translates to:
  /// **'단서'**
  String get evSpanCue;

  /// No description provided for @evKindCalendar.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get evKindCalendar;

  /// No description provided for @evKindExpense.
  ///
  /// In ko, this message translates to:
  /// **'지출'**
  String get evKindExpense;

  /// No description provided for @evKindIncome.
  ///
  /// In ko, this message translates to:
  /// **'수입'**
  String get evKindIncome;

  /// No description provided for @evKindAlarm.
  ///
  /// In ko, this message translates to:
  /// **'알람'**
  String get evKindAlarm;

  /// No description provided for @evKindMood.
  ///
  /// In ko, this message translates to:
  /// **'기분'**
  String get evKindMood;

  /// No description provided for @evKindTask.
  ///
  /// In ko, this message translates to:
  /// **'끝낸 할 일'**
  String get evKindTask;

  /// No description provided for @evKindGoal.
  ///
  /// In ko, this message translates to:
  /// **'목표'**
  String get evKindGoal;

  /// No description provided for @evFieldTitle.
  ///
  /// In ko, this message translates to:
  /// **'이름'**
  String get evFieldTitle;

  /// No description provided for @evFieldDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜'**
  String get evFieldDate;

  /// No description provided for @evFieldTime.
  ///
  /// In ko, this message translates to:
  /// **'시각'**
  String get evFieldTime;

  /// No description provided for @evFieldEnd.
  ///
  /// In ko, this message translates to:
  /// **'끝'**
  String get evFieldEnd;

  /// No description provided for @evFieldAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액'**
  String get evFieldAmount;

  /// No description provided for @evFieldCategory.
  ///
  /// In ko, this message translates to:
  /// **'분류'**
  String get evFieldCategory;

  /// No description provided for @evFieldRepeat.
  ///
  /// In ko, this message translates to:
  /// **'반복'**
  String get evFieldRepeat;

  /// No description provided for @evFieldRecurDay.
  ///
  /// In ko, this message translates to:
  /// **'매달 받는 날'**
  String get evFieldRecurDay;

  /// No description provided for @evAllDay.
  ///
  /// In ko, this message translates to:
  /// **'종일'**
  String get evAllDay;

  /// No description provided for @evDefaultName.
  ///
  /// In ko, this message translates to:
  /// **'기본 이름'**
  String get evDefaultName;

  /// No description provided for @evRepeatDaily.
  ///
  /// In ko, this message translates to:
  /// **'매일'**
  String get evRepeatDaily;

  /// No description provided for @evRepeatWeekly.
  ///
  /// In ko, this message translates to:
  /// **'매주'**
  String get evRepeatWeekly;

  /// No description provided for @evRepeatMonthly.
  ///
  /// In ko, this message translates to:
  /// **'매달'**
  String get evRepeatMonthly;

  /// No description provided for @evDayOfMonth.
  ///
  /// In ko, this message translates to:
  /// **'{day}일'**
  String evDayOfMonth(String day);

  /// No description provided for @evSrcSentence.
  ///
  /// In ko, this message translates to:
  /// **'문장의 ‘{phrase}’'**
  String evSrcSentence(String phrase);

  /// No description provided for @evSrcComputed.
  ///
  /// In ko, this message translates to:
  /// **'‘{phrase}’ → {value}'**
  String evSrcComputed(String phrase, String value);

  /// No description provided for @evHowClock.
  ///
  /// In ko, this message translates to:
  /// **'오늘 기준으로 계산'**
  String get evHowClock;

  /// No description provided for @evHowMatches.
  ///
  /// In ko, this message translates to:
  /// **'문장의 말과 같아요'**
  String get evHowMatches;

  /// No description provided for @evSrcAmpmGuess.
  ///
  /// In ko, this message translates to:
  /// **'오전/오후를 말하지 않아 더 흔한 쪽으로 골랐어요. 결과 알림의 버튼으로 바꿀 수 있어요.'**
  String get evSrcAmpmGuess;

  /// No description provided for @evSrcAmpmCue.
  ///
  /// In ko, this message translates to:
  /// **'오전/오후는 ‘{cue}’ 낱말로 골랐어요'**
  String evSrcAmpmCue(String cue);

  /// No description provided for @evSrcLearned.
  ///
  /// In ko, this message translates to:
  /// **'오전/오후는 지난번에 고친 것을 배워 골랐어요'**
  String get evSrcLearned;

  /// No description provided for @evSrcCategoryCue.
  ///
  /// In ko, this message translates to:
  /// **'‘{cue}’ 낱말로 분류를 골랐어요'**
  String evSrcCategoryCue(String cue);

  /// No description provided for @evSrcUsualLength.
  ///
  /// In ko, this message translates to:
  /// **'끝은 말하지 않아 평소 길이({length})로 채웠어요'**
  String evSrcUsualLength(String length);

  /// No description provided for @evSrcInherited.
  ///
  /// In ko, this message translates to:
  /// **'날짜 말이 없어 앞 일정의 날짜를 따랐어요'**
  String get evSrcInherited;

  /// No description provided for @evSrcPastSpend.
  ///
  /// In ko, this message translates to:
  /// **'이미 쓴 돈이라 미래 날짜 대신 오늘로 기록했어요'**
  String get evSrcPastSpend;

  /// No description provided for @evSrcToday.
  ///
  /// In ko, this message translates to:
  /// **'날짜를 말하지 않아 오늘로 기록했어요'**
  String get evSrcToday;

  /// No description provided for @evSrcReceiptToday.
  ///
  /// In ko, this message translates to:
  /// **'영수증은 찍힌 날짜 대신 오늘로 기록해요'**
  String get evSrcReceiptToday;

  /// No description provided for @evSrcAllDay.
  ///
  /// In ko, this message translates to:
  /// **'시각을 말하지 않아 종일 일정이에요'**
  String get evSrcAllDay;

  /// No description provided for @evSrcRemoved.
  ///
  /// In ko, this message translates to:
  /// **'문장에 시각이 없어서 비웠어요'**
  String get evSrcRemoved;

  /// No description provided for @evSrcDefaultName.
  ///
  /// In ko, this message translates to:
  /// **'이름을 말하지 않아 기본 이름을 썼어요'**
  String get evSrcDefaultName;

  /// No description provided for @evSrcRuleFilled.
  ///
  /// In ko, this message translates to:
  /// **'문장대로 채웠어요'**
  String get evSrcRuleFilled;

  /// No description provided for @evSrcModel.
  ///
  /// In ko, this message translates to:
  /// **'문장에 그대로 있지는 않아 앞뒤 말로 짐작했어요. 다르면 아래에 알려 주세요.'**
  String get evSrcModel;

  /// No description provided for @evNoteInventedTime.
  ///
  /// In ko, this message translates to:
  /// **'문장에 없는 시각({time})이 붙어 있어서 지우고 종일 일정으로 저장했어요'**
  String evNoteInventedTime(String time);

  /// No description provided for @evNoteAmountlessExpense.
  ///
  /// In ko, this message translates to:
  /// **'문장에 금액이 없어서 지출 대신 일정으로 저장했어요'**
  String get evNoteAmountlessExpense;

  /// No description provided for @evNoteAmountlessIncome.
  ///
  /// In ko, this message translates to:
  /// **'문장에 금액이 없어서 수입 대신 일정으로 저장했어요'**
  String get evNoteAmountlessIncome;

  /// No description provided for @evNoteAmountlessDropped.
  ///
  /// In ko, this message translates to:
  /// **'문장에 금액이 없어서 돈 기록은 저장하지 않았어요'**
  String get evNoteAmountlessDropped;

  /// No description provided for @evNoteDate.
  ///
  /// In ko, this message translates to:
  /// **'날짜를 오늘 기준으로 다시 계산했어요: {change}'**
  String evNoteDate(String change);

  /// No description provided for @evNoteYear.
  ///
  /// In ko, this message translates to:
  /// **'연도를 바로잡았어요: {change}'**
  String evNoteYear(String change);

  /// No description provided for @evNotePastSpend.
  ///
  /// In ko, this message translates to:
  /// **'이미 쓴 돈이라 미래 날짜 대신 오늘로 기록했어요: {change}'**
  String evNotePastSpend(String change);

  /// No description provided for @evNoteTime.
  ///
  /// In ko, this message translates to:
  /// **'시각을 문장대로 다시 읽었어요: {change}'**
  String evNoteTime(String change);

  /// No description provided for @evNoteRelative.
  ///
  /// In ko, this message translates to:
  /// **'\'30분 뒤\' 같은 말을 지금 시각 기준으로 계산했어요: {change}'**
  String evNoteRelative(String change);

  /// No description provided for @evNoteRecurDay.
  ///
  /// In ko, this message translates to:
  /// **'반복일을 문장대로 채웠어요: 매달 {day}일'**
  String evNoteRecurDay(String day);

  /// No description provided for @evNoteAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액을 문장대로 다시 계산했어요: {change}'**
  String evNoteAmount(String change);

  /// No description provided for @evNoteGhostAmount.
  ///
  /// In ko, this message translates to:
  /// **'문장에 없는 금액({amount})의 기록을 지웠어요'**
  String evNoteGhostAmount(String amount);

  /// No description provided for @evNoteAlarmToCalendar.
  ///
  /// In ko, this message translates to:
  /// **'알람을 말하지 않아서 알람 대신 일정으로 저장했어요'**
  String get evNoteAlarmToCalendar;

  /// No description provided for @evNoteExpenseToIncome.
  ///
  /// In ko, this message translates to:
  /// **'들어온 돈을 말한 문장이라 지출 대신 수입으로 저장했어요'**
  String get evNoteExpenseToIncome;

  /// No description provided for @evNoteCalendarDropped.
  ///
  /// In ko, this message translates to:
  /// **'할 일을 부탁한 문장이 아니라서 일정은 저장하지 않았어요'**
  String get evNoteCalendarDropped;

  /// No description provided for @evNoteTitle.
  ///
  /// In ko, this message translates to:
  /// **'문장에 없는 이름을 문장의 말로 바꿨어요: {change}'**
  String evNoteTitle(String change);

  /// No description provided for @evNoteZeroAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액이 0원이라 저장하지 않았어요'**
  String get evNoteZeroAmount;

  /// No description provided for @evNoValue.
  ///
  /// In ko, this message translates to:
  /// **'없음'**
  String get evNoValue;

  /// No description provided for @lengthHours.
  ///
  /// In ko, this message translates to:
  /// **'{h}시간'**
  String lengthHours(int h);

  /// No description provided for @lengthMinutes.
  ///
  /// In ko, this message translates to:
  /// **'{m}분'**
  String lengthMinutes(int m);

  /// No description provided for @lengthHoursMinutes.
  ///
  /// In ko, this message translates to:
  /// **'{h}시간 {m}분'**
  String lengthHoursMinutes(int h, int m);

  /// No description provided for @eventLengthLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'일정 길이'**
  String get eventLengthLearnTitle;

  /// No description provided for @eventLengthLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'시작 시각만 말한 일정에 평소 걸리던 만큼 끝 시각을 넣어요.'**
  String get eventLengthLearnDesc;

  /// No description provided for @eventLengthFact.
  ///
  /// In ko, this message translates to:
  /// **'{title}{particle} 보통 {length}'**
  String eventLengthFact(String title, String particle, String length);

  /// No description provided for @eventTitlesLearnTitle.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 일정'**
  String get eventTitlesLearnTitle;

  /// No description provided for @eventTitlesLearnDesc.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓴 일정 제목을 간편 입력과 일정 폼에서 먼저 보여 줘요.'**
  String get eventTitlesLearnDesc;

  /// No description provided for @eventTitlesFact.
  ///
  /// In ko, this message translates to:
  /// **'자주 쓰는 일정: {titles}'**
  String eventTitlesFact(String titles);

  /// No description provided for @resExpense.
  ///
  /// In ko, this message translates to:
  /// **'{when} {label} {amount} 지출을 기록했어요'**
  String resExpense(String when, String label, String amount);

  /// No description provided for @resIncome.
  ///
  /// In ko, this message translates to:
  /// **'{label} {amount} 수입을 기록했어요'**
  String resIncome(String label, String amount);

  /// No description provided for @resAlarm.
  ///
  /// In ko, this message translates to:
  /// **'{when} 알람을 맞췄어요'**
  String resAlarm(String when);

  /// No description provided for @resAlarmLabeled.
  ///
  /// In ko, this message translates to:
  /// **'{when} \'{label}\' 알람을 맞췄어요'**
  String resAlarmLabeled(String when, String label);

  /// No description provided for @resMood.
  ///
  /// In ko, this message translates to:
  /// **'오늘 기분을 기록했어요'**
  String get resMood;

  /// No description provided for @resTask.
  ///
  /// In ko, this message translates to:
  /// **'\'{title}\' 할 일을 완료로 표시했어요'**
  String resTask(String title);

  /// No description provided for @resMany.
  ///
  /// In ko, this message translates to:
  /// **'{n}건을 저장했어요 · {list}'**
  String resMany(int n, String list);

  /// No description provided for @resMore.
  ///
  /// In ko, this message translates to:
  /// **'외 {n}건'**
  String resMore(int n);

  /// No description provided for @resAlarmShort.
  ///
  /// In ko, this message translates to:
  /// **'{when} 알람'**
  String resAlarmShort(String when);

  /// No description provided for @resMoodShort.
  ///
  /// In ko, this message translates to:
  /// **'기분'**
  String get resMoodShort;

  /// No description provided for @resTaskShort.
  ///
  /// In ko, this message translates to:
  /// **'{title} 완료'**
  String resTaskShort(String title);

  /// No description provided for @resGoalShort.
  ///
  /// In ko, this message translates to:
  /// **'{title} 목표'**
  String resGoalShort(String title);

  /// No description provided for @resUndone.
  ///
  /// In ko, this message translates to:
  /// **'방금 저장한 것을 되돌렸어요'**
  String get resUndone;

  /// No description provided for @resUndoneWithSaving.
  ///
  /// In ko, this message translates to:
  /// **'저축 목표에 넣은 {amount}까지 되돌렸어요'**
  String resUndoneWithSaving(String amount);

  /// No description provided for @gateLimitDaily.
  ///
  /// In ko, this message translates to:
  /// **'오늘 사용 한도를 넘었어요. {time}에 다시 열려요.'**
  String gateLimitDaily(String time);

  /// No description provided for @gateLimitMonthly.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 사용 한도를 넘었어요. {date}에 다시 열려요.'**
  String gateLimitMonthly(String date);

  /// No description provided for @gateFeatureLocked.
  ///
  /// In ko, this message translates to:
  /// **'현재 요금제에서는 쓸 수 없는 기능이에요. 설정 > 계정에서 확인해 주세요.'**
  String get gateFeatureLocked;

  /// No description provided for @decomposeFailedGeneric.
  ///
  /// In ko, this message translates to:
  /// **'목표 분해에 실패했어요. 잠시 후 다시 시도해 주세요.'**
  String get decomposeFailedGeneric;

  /// No description provided for @setLanguage.
  ///
  /// In ko, this message translates to:
  /// **'언어'**
  String get setLanguage;

  /// No description provided for @langKorean.
  ///
  /// In ko, this message translates to:
  /// **'한국어'**
  String get langKorean;

  /// No description provided for @langEnglish.
  ///
  /// In ko, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// No description provided for @langSystem.
  ///
  /// In ko, this message translates to:
  /// **'시스템 설정'**
  String get langSystem;

  /// No description provided for @templateLoadedMsg.
  ///
  /// In ko, this message translates to:
  /// **'템플릿을 불러왔어요. 원하는 태스크만 선택해 확정하세요.'**
  String get templateLoadedMsg;

  /// No description provided for @levelShort.
  ///
  /// In ko, this message translates to:
  /// **'Lv.{level}'**
  String levelShort(int level);

  /// No description provided for @xpAmount.
  ///
  /// In ko, this message translates to:
  /// **'{xp} XP'**
  String xpAmount(int xp);

  /// No description provided for @calAllDay.
  ///
  /// In ko, this message translates to:
  /// **'종일'**
  String get calAllDay;

  /// No description provided for @ddayToday.
  ///
  /// In ko, this message translates to:
  /// **'D-Day'**
  String get ddayToday;

  /// No description provided for @ddayBefore.
  ///
  /// In ko, this message translates to:
  /// **'D-{days}'**
  String ddayBefore(int days);

  /// No description provided for @ddayAfter.
  ///
  /// In ko, this message translates to:
  /// **'D+{days}'**
  String ddayAfter(int days);

  /// No description provided for @dueTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일'**
  String get dueTomorrow;

  /// No description provided for @taskDoneXp.
  ///
  /// In ko, this message translates to:
  /// **'완료! +10 XP'**
  String get taskDoneXp;

  /// No description provided for @taskMarkDone.
  ///
  /// In ko, this message translates to:
  /// **'완료'**
  String get taskMarkDone;

  /// No description provided for @taskMarkUndone.
  ///
  /// In ko, this message translates to:
  /// **'완료 취소'**
  String get taskMarkUndone;

  /// No description provided for @taskMoveToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘로 옮기기'**
  String get taskMoveToday;

  /// No description provided for @taskMovedToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘로 옮겼어요.'**
  String get taskMovedToday;

  /// No description provided for @taskMoveTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일로'**
  String get taskMoveTomorrow;

  /// No description provided for @taskMovedTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일로 옮겼어요.'**
  String get taskMovedTomorrow;

  /// No description provided for @taskMoveDayLater.
  ///
  /// In ko, this message translates to:
  /// **'하루 뒤로'**
  String get taskMoveDayLater;

  /// No description provided for @taskMovedDayLater.
  ///
  /// In ko, this message translates to:
  /// **'하루 뒤로 옮겼어요.'**
  String get taskMovedDayLater;

  /// No description provided for @taskScheduleEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정으로 잡기'**
  String get taskScheduleEvent;

  /// No description provided for @taskDeleted.
  ///
  /// In ko, this message translates to:
  /// **'할 일을 지웠어요.'**
  String get taskDeleted;

  /// No description provided for @goalDoneXp.
  ///
  /// In ko, this message translates to:
  /// **'목표 달성! +100 XP 🎉'**
  String get goalDoneXp;

  /// No description provided for @addIncomeBtn.
  ///
  /// In ko, this message translates to:
  /// **'수입 등록'**
  String get addIncomeBtn;

  /// No description provided for @addExpenseBtn.
  ///
  /// In ko, this message translates to:
  /// **'지출 등록'**
  String get addExpenseBtn;

  /// No description provided for @allListSection.
  ///
  /// In ko, this message translates to:
  /// **'전체 내역'**
  String get allListSection;

  /// No description provided for @incomeListSection.
  ///
  /// In ko, this message translates to:
  /// **'수입 내역'**
  String get incomeListSection;

  /// No description provided for @historyEmpty.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 내역이 없어요.'**
  String get historyEmpty;

  /// No description provided for @incomesEmpty.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 수입이 없어요.'**
  String get incomesEmpty;

  /// No description provided for @tasksSection.
  ///
  /// In ko, this message translates to:
  /// **'태스크'**
  String get tasksSection;

  /// No description provided for @otherCategory.
  ///
  /// In ko, this message translates to:
  /// **'기타'**
  String get otherCategory;

  /// No description provided for @moreTasksN.
  ///
  /// In ko, this message translates to:
  /// **'외 {n}개 태스크'**
  String moreTasksN(int n);

  /// No description provided for @streakDaysChip.
  ///
  /// In ko, this message translates to:
  /// **'{n}일 연속'**
  String streakDaysChip(int n);

  /// No description provided for @streakWeekChip.
  ///
  /// In ko, this message translates to:
  /// **'이번 주 {n}회'**
  String streakWeekChip(int n);

  /// No description provided for @setOfflineModel.
  ///
  /// In ko, this message translates to:
  /// **'오프라인 AI 모델'**
  String get setOfflineModel;

  /// No description provided for @setOfflineModelOff.
  ///
  /// In ko, this message translates to:
  /// **'네트워크 없이도 기본 기능을 처리해요 (약 284MB)'**
  String get setOfflineModelOff;

  /// No description provided for @setOfflineModelOn.
  ///
  /// In ko, this message translates to:
  /// **'설치했어요 · 네트워크 없이도 입력을 처리해요'**
  String get setOfflineModelOn;

  /// No description provided for @modelDownloadBtn.
  ///
  /// In ko, this message translates to:
  /// **'다운로드'**
  String get modelDownloadBtn;

  /// No description provided for @modelDownloadDone.
  ///
  /// In ko, this message translates to:
  /// **'오프라인 모델을 설치했어요.'**
  String get modelDownloadDone;

  /// No description provided for @modelDownloadFail.
  ///
  /// In ko, this message translates to:
  /// **'다운로드에 실패했어요. 네트워크를 확인해 주세요.'**
  String get modelDownloadFail;

  /// No description provided for @modelDeleted.
  ///
  /// In ko, this message translates to:
  /// **'오프라인 모델을 지웠어요.'**
  String get modelDeleted;

  /// No description provided for @setLicenses.
  ///
  /// In ko, this message translates to:
  /// **'오픈소스 라이선스'**
  String get setLicenses;

  /// No description provided for @setLicensesSub.
  ///
  /// In ko, this message translates to:
  /// **'사용된 패키지·폰트·AI 모델 고지'**
  String get setLicensesSub;

  /// No description provided for @setImportPick.
  ///
  /// In ko, this message translates to:
  /// **'파일 선택'**
  String get setImportPick;

  /// No description provided for @setAppLock.
  ///
  /// In ko, this message translates to:
  /// **'앱 잠금'**
  String get setAppLock;

  /// No description provided for @setAppLockSub.
  ///
  /// In ko, this message translates to:
  /// **'앱을 열 때 생체 인증이나 기기 잠금으로 확인해요'**
  String get setAppLockSub;

  /// No description provided for @appLockReason.
  ///
  /// In ko, this message translates to:
  /// **'D-AI-LY 잠금을 해제하려면 본인 확인이 필요해요'**
  String get appLockReason;

  /// No description provided for @appLockLockedMsg.
  ///
  /// In ko, this message translates to:
  /// **'앱이 잠겨 있어요'**
  String get appLockLockedMsg;

  /// No description provided for @appLockUnlockBtn.
  ///
  /// In ko, this message translates to:
  /// **'잠금 해제'**
  String get appLockUnlockBtn;

  /// No description provided for @inputAlarmDefaultLabel.
  ///
  /// In ko, this message translates to:
  /// **'알람'**
  String get inputAlarmDefaultLabel;

  /// No description provided for @alarmsEmpty.
  ///
  /// In ko, this message translates to:
  /// **'맞춰 둔 알람이 없어요'**
  String get alarmsEmpty;

  /// No description provided for @alarmsEmptySub.
  ///
  /// In ko, this message translates to:
  /// **'\'7시에 깨워줘\'처럼 입력하거나 + 버튼으로 맞추면 여기에 보여요'**
  String get alarmsEmptySub;

  /// No description provided for @alarmsAdd.
  ///
  /// In ko, this message translates to:
  /// **'알람 맞추기'**
  String get alarmsAdd;

  /// No description provided for @alarmTurnOff.
  ///
  /// In ko, this message translates to:
  /// **'알람 끄기'**
  String get alarmTurnOff;

  /// No description provided for @alarmTurnedOff.
  ///
  /// In ko, this message translates to:
  /// **'알람을 껐어요.'**
  String get alarmTurnedOff;

  /// No description provided for @alarmRestored.
  ///
  /// In ko, this message translates to:
  /// **'알람을 다시 맞췄어요'**
  String get alarmRestored;

  /// No description provided for @alarmUnavailable.
  ///
  /// In ko, this message translates to:
  /// **'이 기기에서는 알람을 맞출 수 없어요. 알림이 꺼져 있다면 기기 설정에서 D-AI-LY 알림을 켜 주세요.'**
  String get alarmUnavailable;

  /// No description provided for @photoScheduleTooltip.
  ///
  /// In ko, this message translates to:
  /// **'사진으로 일정 추가'**
  String get photoScheduleTooltip;

  /// No description provided for @photoScheduleTitle.
  ///
  /// In ko, this message translates to:
  /// **'시간표에서 찾은 수업'**
  String get photoScheduleTitle;

  /// No description provided for @photoScheduleHint.
  ///
  /// In ko, this message translates to:
  /// **'저장할 수업을 고르세요. 매주 같은 요일·시각에 반복돼요.'**
  String get photoScheduleHint;

  /// No description provided for @photoScheduleSave.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 저장'**
  String photoScheduleSave(int count);

  /// No description provided for @photoScheduleSaved.
  ///
  /// In ko, this message translates to:
  /// **'일정 {count}개를 저장했어요.'**
  String photoScheduleSaved(int count);

  /// No description provided for @photoScheduleSavedSkipped.
  ///
  /// In ko, this message translates to:
  /// **'일정 {count}개를 저장했어요. 이미 있는 {skipped}개는 건너뛰었어요.'**
  String photoScheduleSavedSkipped(int count, int skipped);

  /// No description provided for @photoScheduleAllExisting.
  ///
  /// In ko, this message translates to:
  /// **'고른 수업은 이미 캘린더에 있어요.'**
  String get photoScheduleAllExisting;

  /// No description provided for @photoScheduleFailed.
  ///
  /// In ko, this message translates to:
  /// **'사진을 읽지 못했어요.'**
  String get photoScheduleFailed;

  /// No description provided for @weekdayShort.
  ///
  /// In ko, this message translates to:
  /// **'{weekday, select, 1{월} 2{화} 3{수} 4{목} 5{금} 6{토} other{일}}'**
  String weekdayShort(String weekday);

  /// No description provided for @weekdayLong.
  ///
  /// In ko, this message translates to:
  /// **'{weekday, select, 1{월요일} 2{화요일} 3{수요일} 4{목요일} 5{금요일} 6{토요일} other{일요일}}'**
  String weekdayLong(String weekday);

  /// No description provided for @photoScheduleTitleEvents.
  ///
  /// In ko, this message translates to:
  /// **'사진에서 찾은 일정'**
  String get photoScheduleTitleEvents;

  /// No description provided for @photoScheduleHintEvents.
  ///
  /// In ko, this message translates to:
  /// **'저장할 일정을 고르세요.'**
  String get photoScheduleHintEvents;

  /// No description provided for @photoScheduleUntimed.
  ///
  /// In ko, this message translates to:
  /// **'시간이 없는 수업은 저장하지 않아요: {names}'**
  String photoScheduleUntimed(String names);

  /// No description provided for @photoScheduleNotFound.
  ///
  /// In ko, this message translates to:
  /// **'사진에서 일정을 찾지 못했어요.'**
  String get photoScheduleNotFound;

  /// No description provided for @diaryTooltip.
  ///
  /// In ko, this message translates to:
  /// **'하루 한 줄 일기'**
  String get diaryTooltip;

  /// No description provided for @diaryTitle.
  ///
  /// In ko, this message translates to:
  /// **'하루 한 줄 일기'**
  String get diaryTitle;

  /// No description provided for @diaryHint.
  ///
  /// In ko, this message translates to:
  /// **'예: 점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 9시 회의 준비 좀 힘들다'**
  String get diaryHint;

  /// No description provided for @diaryAnalyze.
  ///
  /// In ko, this message translates to:
  /// **'정리하기'**
  String get diaryAnalyze;

  /// No description provided for @diarySave.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 기록'**
  String diarySave(int count);

  /// No description provided for @diarySaved.
  ///
  /// In ko, this message translates to:
  /// **'일기에서 {count}개를 기록했어요.'**
  String diarySaved(int count);

  /// No description provided for @diaryFoundOnline.
  ///
  /// In ko, this message translates to:
  /// **'일기에서 찾은 항목이에요. 기록할 것만 남기세요.'**
  String get diaryFoundOnline;

  /// No description provided for @diaryFoundOffline.
  ///
  /// In ko, this message translates to:
  /// **'오프라인이라 기기에서 찾았어요. 기록할 것만 남기세요.'**
  String get diaryFoundOffline;

  /// No description provided for @diaryNothingFound.
  ///
  /// In ko, this message translates to:
  /// **'기록할 만한 지출·할 일·일정·기분을 찾지 못했어요.'**
  String get diaryNothingFound;

  /// No description provided for @diaryFailed.
  ///
  /// In ko, this message translates to:
  /// **'일기를 정리하지 못했어요.'**
  String get diaryFailed;

  /// No description provided for @diaryKindExpense.
  ///
  /// In ko, this message translates to:
  /// **'지출'**
  String get diaryKindExpense;

  /// No description provided for @diaryKindIncome.
  ///
  /// In ko, this message translates to:
  /// **'수입'**
  String get diaryKindIncome;

  /// No description provided for @diaryKindTask.
  ///
  /// In ko, this message translates to:
  /// **'끝낸 할 일'**
  String get diaryKindTask;

  /// No description provided for @diaryKindEvent.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get diaryKindEvent;

  /// No description provided for @diaryKindMood.
  ///
  /// In ko, this message translates to:
  /// **'오늘의 기분'**
  String get diaryKindMood;

  /// No description provided for @planContextBusy.
  ///
  /// In ko, this message translates to:
  /// **'일정이 많은 {days}요일은 피했어요'**
  String planContextBusy(String days);

  /// No description provided for @planContextPreferred.
  ///
  /// In ko, this message translates to:
  /// **'평소 잘 끝내는 {days}요일에 배치했어요'**
  String planContextPreferred(String days);

  /// No description provided for @planContextSmall.
  ///
  /// In ko, this message translates to:
  /// **'최근 완료율이 낮아 작게 나눴어요'**
  String get planContextSmall;

  /// No description provided for @viewMonth.
  ///
  /// In ko, this message translates to:
  /// **'월'**
  String get viewMonth;

  /// No description provided for @viewWeek.
  ///
  /// In ko, this message translates to:
  /// **'주'**
  String get viewWeek;

  /// No description provided for @viewThreeDay.
  ///
  /// In ko, this message translates to:
  /// **'3일'**
  String get viewThreeDay;

  /// No description provided for @viewList.
  ///
  /// In ko, this message translates to:
  /// **'목록'**
  String get viewList;

  /// No description provided for @moneyViewList.
  ///
  /// In ko, this message translates to:
  /// **'내역'**
  String get moneyViewList;

  /// No description provided for @moneyViewCalendar.
  ///
  /// In ko, this message translates to:
  /// **'달력'**
  String get moneyViewCalendar;

  /// No description provided for @moneyViewCategory.
  ///
  /// In ko, this message translates to:
  /// **'카테고리'**
  String get moneyViewCategory;

  /// No description provided for @moneyViewWeekly.
  ///
  /// In ko, this message translates to:
  /// **'주간'**
  String get moneyViewWeekly;

  /// No description provided for @a11yPrevRange.
  ///
  /// In ko, this message translates to:
  /// **'이전'**
  String get a11yPrevRange;

  /// No description provided for @a11yNextRange.
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get a11yNextRange;

  /// No description provided for @agendaEmpty.
  ///
  /// In ko, this message translates to:
  /// **'앞으로 30일 동안 일정이 없어요.'**
  String get agendaEmpty;

  /// No description provided for @moneyDayEmpty.
  ///
  /// In ko, this message translates to:
  /// **'이 날 지출이 없어요.'**
  String get moneyDayEmpty;

  /// No description provided for @weekNth.
  ///
  /// In ko, this message translates to:
  /// **'{n}주차'**
  String weekNth(int n);

  /// No description provided for @weekCount.
  ///
  /// In ko, this message translates to:
  /// **'{count}건'**
  String weekCount(int count);

  /// No description provided for @weekTopCategory.
  ///
  /// In ko, this message translates to:
  /// **'최다 {category}'**
  String weekTopCategory(String category);

  /// No description provided for @reportReadyNotification.
  ///
  /// In ko, this message translates to:
  /// **'지난 한 주 회고가 준비됐어요.'**
  String get reportReadyNotification;

  /// No description provided for @reportSpent.
  ///
  /// In ko, this message translates to:
  /// **'이번 주 지출은 {amount}원이에요.'**
  String reportSpent(String amount);

  /// No description provided for @reportSpendUp.
  ///
  /// In ko, this message translates to:
  /// **'지난주보다 {amount}원 더 썼어요.'**
  String reportSpendUp(String amount);

  /// No description provided for @reportSpendDown.
  ///
  /// In ko, this message translates to:
  /// **'지난주보다 {amount}원 덜 썼어요.'**
  String reportSpendDown(String amount);

  /// No description provided for @reportTopCategory.
  ///
  /// In ko, this message translates to:
  /// **'\'{category}\' 지출이 가장 많았어요.'**
  String reportTopCategory(String category);

  /// No description provided for @reportTasks.
  ///
  /// In ko, this message translates to:
  /// **'할 일 {planned}개 중 {done}개를 끝냈어요.'**
  String reportTasks(int planned, int done);

  /// No description provided for @reportBusyDay.
  ///
  /// In ko, this message translates to:
  /// **'{day}요일에 일정이 가장 많았어요.'**
  String reportBusyDay(String day);

  /// No description provided for @reportLowMoodDay.
  ///
  /// In ko, this message translates to:
  /// **'{day}요일 기분이 가장 낮았어요.'**
  String reportLowMoodDay(String day);

  /// No description provided for @reportSuggestBusyMood.
  ///
  /// In ko, this message translates to:
  /// **'다음 주 {day}요일엔 일정을 하나 줄여 보세요.'**
  String reportSuggestBusyMood(String day);

  /// No description provided for @reportSuggestSmaller.
  ///
  /// In ko, this message translates to:
  /// **'다음 주엔 할 일을 조금 더 작게 나눠 보세요.'**
  String get reportSuggestSmaller;

  /// No description provided for @reportSuggestSpend.
  ///
  /// In ko, this message translates to:
  /// **'다음 주엔 \'{category}\' 지출을 한 번만 줄여 볼까요?'**
  String reportSuggestSpend(String category);

  /// No description provided for @reportSuggestKeep.
  ///
  /// In ko, this message translates to:
  /// **'이번 주 흐름을 다음 주에도 이어 가 보세요.'**
  String get reportSuggestKeep;

  /// No description provided for @reportTitle.
  ///
  /// In ko, this message translates to:
  /// **'주간 회고'**
  String get reportTitle;

  /// No description provided for @reportTooltip.
  ///
  /// In ko, this message translates to:
  /// **'주간 회고'**
  String get reportTooltip;

  /// No description provided for @reportEmptyTitle.
  ///
  /// In ko, this message translates to:
  /// **'아직 회고가 없어요'**
  String get reportEmptyTitle;

  /// 주간 회고 빈 화면의 부제(제목은 reportEmptyTitle). 회고는 일요일 18시 이후 첫 하루 작업 때 만들어진다.
  ///
  /// In ko, this message translates to:
  /// **'기록이 쌓이면 일요일 저녁부터\n지난 한 주를 정리해 드려요.'**
  String get reportEmpty;

  /// No description provided for @reportThisWeekSoFar.
  ///
  /// In ko, this message translates to:
  /// **'이번 주 지금까지 보기'**
  String get reportThisWeekSoFar;

  /// No description provided for @reportInProgress.
  ///
  /// In ko, this message translates to:
  /// **'진행 중'**
  String get reportInProgress;

  /// No description provided for @reportNextWeek.
  ///
  /// In ko, this message translates to:
  /// **'다음 주 제안'**
  String get reportNextWeek;

  /// No description provided for @reportFromTemplate.
  ///
  /// In ko, this message translates to:
  /// **'기기에서 만든 기본 회고예요.'**
  String get reportFromTemplate;

  /// No description provided for @reportStatSpend.
  ///
  /// In ko, this message translates to:
  /// **'지출'**
  String get reportStatSpend;

  /// No description provided for @reportStatTasks.
  ///
  /// In ko, this message translates to:
  /// **'완료'**
  String get reportStatTasks;

  /// No description provided for @reportStatMood.
  ///
  /// In ko, this message translates to:
  /// **'기분'**
  String get reportStatMood;

  /// No description provided for @reportStatEvents.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get reportStatEvents;

  /// No description provided for @reportNoData.
  ///
  /// In ko, this message translates to:
  /// **'이 주에는 기록이 없어요.'**
  String get reportNoData;

  /// No description provided for @calReminderSoon.
  ///
  /// In ko, this message translates to:
  /// **'{time}에 시작해요 · {minutes}분 전 알림'**
  String calReminderSoon(String time, int minutes);

  /// No description provided for @calReminderAllDay.
  ///
  /// In ko, this message translates to:
  /// **'내일 종일 일정이에요'**
  String get calReminderAllDay;

  /// No description provided for @notifTaskDone.
  ///
  /// In ko, this message translates to:
  /// **'완료'**
  String get notifTaskDone;

  /// No description provided for @notifTaskTomorrow.
  ///
  /// In ko, this message translates to:
  /// **'내일로'**
  String get notifTaskTomorrow;

  /// No description provided for @notifRemindLater.
  ///
  /// In ko, this message translates to:
  /// **'30분 뒤 다시'**
  String get notifRemindLater;

  /// No description provided for @notifReply.
  ///
  /// In ko, this message translates to:
  /// **'답하기'**
  String get notifReply;

  /// No description provided for @notifReplySend.
  ///
  /// In ko, this message translates to:
  /// **'보내기'**
  String get notifReplySend;

  /// No description provided for @notifReplyHint.
  ///
  /// In ko, this message translates to:
  /// **'한 줄이면 충분해요'**
  String get notifReplyHint;

  /// No description provided for @notifOpenCalendar.
  ///
  /// In ko, this message translates to:
  /// **'일정 보기'**
  String get notifOpenCalendar;

  /// No description provided for @notifRecord.
  ///
  /// In ko, this message translates to:
  /// **'기록하기'**
  String get notifRecord;

  /// No description provided for @eveningPromptTitle.
  ///
  /// In ko, this message translates to:
  /// **'하루 마무리'**
  String get eveningPromptTitle;

  /// No description provided for @eveningPromptBody.
  ///
  /// In ko, this message translates to:
  /// **'오늘 쓴 돈이나 한 일, 한 줄로 알려 주세요'**
  String get eveningPromptBody;

  /// No description provided for @morningBriefTitle.
  ///
  /// In ko, this message translates to:
  /// **'좋은 아침이에요'**
  String get morningBriefTitle;

  /// No description provided for @morningBriefEvents.
  ///
  /// In ko, this message translates to:
  /// **'오늘 일정 {n}개'**
  String morningBriefEvents(int n);

  /// No description provided for @morningBriefTasks.
  ///
  /// In ko, this message translates to:
  /// **'할 일 {n}개'**
  String morningBriefTasks(int n);

  /// No description provided for @morningBriefBudgetLeft.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 예산 {p}% 남음'**
  String morningBriefBudgetLeft(int p);

  /// No description provided for @morningBriefBudgetOver.
  ///
  /// In ko, this message translates to:
  /// **'이번 달 예산을 넘었어요'**
  String get morningBriefBudgetOver;

  /// No description provided for @morningBriefEmpty.
  ///
  /// In ko, this message translates to:
  /// **'오늘은 비어 있어요. 하나 적어 볼까요?'**
  String get morningBriefEmpty;

  /// No description provided for @setPrivacy.
  ///
  /// In ko, this message translates to:
  /// **'개인정보 처리방침'**
  String get setPrivacy;

  /// No description provided for @setPrivacySub.
  ///
  /// In ko, this message translates to:
  /// **'기기에 남는 것, 서버로 가는 것과 보관 기간'**
  String get setPrivacySub;

  /// No description provided for @setPrivacyKoreanOnly.
  ///
  /// In ko, this message translates to:
  /// **'This policy is available in Korean only for now.'**
  String get setPrivacyKoreanOnly;

  /// No description provided for @setWipe.
  ///
  /// In ko, this message translates to:
  /// **'기기 기록 모두 지우기'**
  String get setWipe;

  /// No description provided for @setWipeSub.
  ///
  /// In ko, this message translates to:
  /// **'일정·지출·목표·기분·입력 기록과 기기 안 백업을 지워요'**
  String get setWipeSub;

  /// No description provided for @setWipeConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'기기 기록을 모두 지울까요?'**
  String get setWipeConfirmTitle;

  /// No description provided for @setWipeConfirmBody.
  ///
  /// In ko, this message translates to:
  /// **'일정, 지출·수입·예산, 목표·태스크, 기분, 입력한 문장 기록, 최근 검색어, 주간 회고, 예약된 알림, 기기 안의 백업 파일이 지워져요.\n\n앱 설정과 오프라인 모델은 남아요. 서버 동기화 사본은 동기화를 끄거나 계정을 삭제하면 지워져요.\n\n남겨 두려면 먼저 \'데이터 내보내기\'로 파일을 기기 밖에 보관해 두세요.'**
  String get setWipeConfirmBody;

  /// No description provided for @setWipeContinue.
  ///
  /// In ko, this message translates to:
  /// **'계속'**
  String get setWipeContinue;

  /// No description provided for @setWipeFinalTitle.
  ///
  /// In ko, this message translates to:
  /// **'되돌릴 수 없어요'**
  String get setWipeFinalTitle;

  /// No description provided for @setWipeFinalBody.
  ///
  /// In ko, this message translates to:
  /// **'지운 기록은 기기 밖에 보관한 백업 파일로만 되살릴 수 있어요. 정말 지울까요?'**
  String get setWipeFinalBody;

  /// No description provided for @setWipeAction.
  ///
  /// In ko, this message translates to:
  /// **'모두 지우기'**
  String get setWipeAction;

  /// No description provided for @setWipeDone.
  ///
  /// In ko, this message translates to:
  /// **'기기 기록을 모두 지웠어요'**
  String get setWipeDone;

  /// No description provided for @chatImportTooltip.
  ///
  /// In ko, this message translates to:
  /// **'대화에서 기록 찾기'**
  String get chatImportTooltip;

  /// No description provided for @chatImportTitle.
  ///
  /// In ko, this message translates to:
  /// **'대화에서 기록 찾기'**
  String get chatImportTitle;

  /// No description provided for @chatImportHint.
  ///
  /// In ko, this message translates to:
  /// **'카톡·DM 대화를 붙여 넣거나 스크린샷을 고르세요. 합의된 약속과 내가 내거나 받은 돈만 찾아요. 스크린샷은 기기에서 읽고, 이름은 서버로 보내지 않아요.'**
  String get chatImportHint;

  /// No description provided for @chatPasteLabel.
  ///
  /// In ko, this message translates to:
  /// **'대화 붙여 넣기'**
  String get chatPasteLabel;

  /// No description provided for @chatPickScreenshots.
  ///
  /// In ko, this message translates to:
  /// **'스크린샷 고르기'**
  String get chatPickScreenshots;

  /// No description provided for @chatFind.
  ///
  /// In ko, this message translates to:
  /// **'찾기'**
  String get chatFind;

  /// No description provided for @chatWhoTitle.
  ///
  /// In ko, this message translates to:
  /// **'어느 쪽이 나인가요?'**
  String get chatWhoTitle;

  /// No description provided for @chatWhoHint.
  ///
  /// In ko, this message translates to:
  /// **'고른 이름은 이 기기에만 기억해요.'**
  String get chatWhoHint;

  /// No description provided for @chatWhoNone.
  ///
  /// In ko, this message translates to:
  /// **'나는 대화에 없어요'**
  String get chatWhoNone;

  /// No description provided for @chatPreviewTitle.
  ///
  /// In ko, this message translates to:
  /// **'대화에서 찾은 기록'**
  String get chatPreviewTitle;

  /// No description provided for @chatPreviewHint.
  ///
  /// In ko, this message translates to:
  /// **'합의된 약속과 내가 내거나 받은 돈만 골랐어요. 저장할 것을 고르세요.'**
  String get chatPreviewHint;

  /// No description provided for @chatBaseDay.
  ///
  /// In ko, this message translates to:
  /// **'대화에 날짜가 없어 {day}을 기준으로 계산했어요.'**
  String chatBaseDay(String day);

  /// No description provided for @chatBaseDayChange.
  ///
  /// In ko, this message translates to:
  /// **'날짜 바꾸기'**
  String get chatBaseDayChange;

  /// No description provided for @chatSave.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 저장'**
  String chatSave(int count);

  /// No description provided for @chatSaved.
  ///
  /// In ko, this message translates to:
  /// **'대화에서 {count}개를 기록했어요.'**
  String chatSaved(int count);

  /// No description provided for @chatNothing.
  ///
  /// In ko, this message translates to:
  /// **'대화에서 기록할 약속이나 돈을 찾지 못했어요.'**
  String get chatNothing;

  /// No description provided for @chatReadFailed.
  ///
  /// In ko, this message translates to:
  /// **'대화를 읽지 못했어요. 다시 시도해 주세요.'**
  String get chatReadFailed;

  /// No description provided for @chatEmpty.
  ///
  /// In ko, this message translates to:
  /// **'대화를 찾지 못했어요. 메시지가 보이는 스크린샷이나 대화 글을 넣어 주세요.'**
  String get chatEmpty;

  /// No description provided for @chatSpeakerMe.
  ///
  /// In ko, this message translates to:
  /// **'나'**
  String get chatSpeakerMe;

  /// No description provided for @chatSpeakerOther.
  ///
  /// In ko, this message translates to:
  /// **'상대'**
  String get chatSpeakerOther;

  /// No description provided for @chatNoteDateFromPhrase.
  ///
  /// In ko, this message translates to:
  /// **'{day} 대화 기준으로 \'{phrase}\'의 날짜를 계산했어요'**
  String chatNoteDateFromPhrase(String phrase, String day);

  /// No description provided for @chatNoteDateIsMessageDay.
  ///
  /// In ko, this message translates to:
  /// **'날짜 말이 없어 대화한 날({day})로 두었어요'**
  String chatNoteDateIsMessageDay(String day);

  /// No description provided for @chatNoteDateFromModel.
  ///
  /// In ko, this message translates to:
  /// **'\'{phrase}\'의 날짜는 규칙으로 계산하지 못해 모델이 계산한 날짜를 썼어요'**
  String chatNoteDateFromModel(String phrase);

  /// No description provided for @chatNoteTimeRemoved.
  ///
  /// In ko, this message translates to:
  /// **'대화에 없는 시각 {time}을 지우고 종일로 두었어요'**
  String chatNoteTimeRemoved(String time);

  /// No description provided for @chatNoteShare.
  ///
  /// In ko, this message translates to:
  /// **'총 {total}원을 {count}명으로 나눈 몫이에요'**
  String chatNoteShare(String total, String count);

  /// No description provided for @chatDropped.
  ///
  /// In ko, this message translates to:
  /// **'대화에 적힌 금액이나 날짜와 맞지 않는 {count}개는 뺐어요.'**
  String chatDropped(int count);

  /// No description provided for @chatOfferClipboard.
  ///
  /// In ko, this message translates to:
  /// **'복사한 대화: \'{text}\''**
  String chatOfferClipboard(String text);

  /// No description provided for @chatOfferShared.
  ///
  /// In ko, this message translates to:
  /// **'공유한 대화: \'{text}\''**
  String chatOfferShared(String text);

  /// No description provided for @chatOfferAction.
  ///
  /// In ko, this message translates to:
  /// **'대화에서 찾기'**
  String get chatOfferAction;

  /// No description provided for @shareImageChat.
  ///
  /// In ko, this message translates to:
  /// **'대화 스크린샷으로 읽기'**
  String get shareImageChat;

  /// No description provided for @expenseSourceChat.
  ///
  /// In ko, this message translates to:
  /// **'대화'**
  String get expenseSourceChat;

  /// No description provided for @chatCaptureRegion.
  ///
  /// In ko, this message translates to:
  /// **'화면에서 잡기'**
  String get chatCaptureRegion;

  /// No description provided for @chatPasteCapture.
  ///
  /// In ko, this message translates to:
  /// **'복사한 캡처 붙여 넣기'**
  String get chatPasteCapture;

  /// No description provided for @chatOpenFile.
  ///
  /// In ko, this message translates to:
  /// **'대화 파일 열기'**
  String get chatOpenFile;

  /// No description provided for @chatCaptureHintMac.
  ///
  /// In ko, this message translates to:
  /// **'⌘⇧⌃4로 대화 부분을 잡아 복사했다면 ⌘V로 바로 읽어요.'**
  String get chatCaptureHintMac;

  /// No description provided for @chatNoClipboardImage.
  ///
  /// In ko, this message translates to:
  /// **'클립보드에 캡처가 없어요. ⌘⇧⌃4로 대화 부분을 잡은 뒤 다시 눌러 주세요.'**
  String get chatNoClipboardImage;

  /// No description provided for @chatCapturePermission.
  ///
  /// In ko, this message translates to:
  /// **'화면을 찍지 못했어요. 시스템 설정 > 개인정보 보호 및 보안 > 화면 및 시스템 오디오 기록에서 D-AI-LY를 허용해 주세요.'**
  String get chatCapturePermission;

  /// No description provided for @chatFileUnreadable.
  ///
  /// In ko, this message translates to:
  /// **'이 파일은 읽을 수 없어요. 카카오톡 \'대화 내보내기\'로 만든 txt·csv 파일이나 스크린샷을 넣어 주세요.'**
  String get chatFileUnreadable;

  /// No description provided for @chatTrimmed.
  ///
  /// In ko, this message translates to:
  /// **'대화가 길어 앞의 {count}개 메시지는 빼고 최근 대화만 읽었어요.'**
  String chatTrimmed(int count);

  /// No description provided for @chatAlreadySaved.
  ///
  /// In ko, this message translates to:
  /// **'이미 있어요'**
  String get chatAlreadySaved;

  /// No description provided for @chatAlreadyHint.
  ///
  /// In ko, this message translates to:
  /// **'이미 저장된 {count}개는 선택을 풀어 두었어요. 다시 넣으려면 골라 주세요.'**
  String chatAlreadyHint(int count);

  /// No description provided for @exhibitLog.
  ///
  /// In ko, this message translates to:
  /// **'전시 기록'**
  String get exhibitLog;

  /// No description provided for @exhibitLogSub.
  ///
  /// In ko, this message translates to:
  /// **'켜 두면 입력한 문장과 저장·정정 결과를 이 기기에만 남겨요. 전시가 끝나면 내보내서 평가와 기기 모델 재학습에 써요'**
  String get exhibitLogSub;

  /// No description provided for @exhibitLogCount.
  ///
  /// In ko, this message translates to:
  /// **'입력 {inputs}건 · 정정 {fixes}건'**
  String exhibitLogCount(int inputs, int fixes);

  /// No description provided for @exhibitLogExport.
  ///
  /// In ko, this message translates to:
  /// **'기록 내보내기'**
  String get exhibitLogExport;

  /// No description provided for @exhibitLogClear.
  ///
  /// In ko, this message translates to:
  /// **'기록 지우기'**
  String get exhibitLogClear;

  /// No description provided for @exhibitLogClearTitle.
  ///
  /// In ko, this message translates to:
  /// **'전시 기록을 모두 지울까요?'**
  String get exhibitLogClearTitle;

  /// No description provided for @exhibitLogClearBody.
  ///
  /// In ko, this message translates to:
  /// **'이 기기에 남은 입력·정정 기록이 지워져요. 남기려면 먼저 내보내 두세요.'**
  String get exhibitLogClearBody;

  /// No description provided for @exhibitLogCleared.
  ///
  /// In ko, this message translates to:
  /// **'전시 기록을 지웠어요'**
  String get exhibitLogCleared;

  /// No description provided for @exhibitLogBadge.
  ///
  /// In ko, this message translates to:
  /// **'입력한 문장을 개선용으로 기록하고 있어요'**
  String get exhibitLogBadge;

  /// No description provided for @fixSetTime.
  ///
  /// In ko, this message translates to:
  /// **'{time}로 정하기'**
  String fixSetTime(String time);

  /// No description provided for @fixTimeSet.
  ///
  /// In ko, this message translates to:
  /// **'{time}로 정했어요'**
  String fixTimeSet(String time);

  /// No description provided for @rewardNext.
  ///
  /// In ko, this message translates to:
  /// **'다음 보상 · Lv.{level} {name}'**
  String rewardNext(int level, String name);

  /// No description provided for @rewardAllOpen.
  ///
  /// In ko, this message translates to:
  /// **'모든 보상을 열었어요'**
  String get rewardAllOpen;

  /// No description provided for @rewardLevelUp.
  ///
  /// In ko, this message translates to:
  /// **'레벨 {level} 달성!'**
  String rewardLevelUp(int level);

  /// No description provided for @rewardNewOpened.
  ///
  /// In ko, this message translates to:
  /// **'새로 열린 보상: {names}'**
  String rewardNewOpened(String names);

  /// No description provided for @rewardSeeAll.
  ///
  /// In ko, this message translates to:
  /// **'보상 보기'**
  String get rewardSeeAll;

  /// No description provided for @rewardOk.
  ///
  /// In ko, this message translates to:
  /// **'확인'**
  String get rewardOk;

  /// No description provided for @rewardEquip.
  ///
  /// In ko, this message translates to:
  /// **'달기'**
  String get rewardEquip;

  /// No description provided for @rewardEquipped.
  ///
  /// In ko, this message translates to:
  /// **'달고 있음'**
  String get rewardEquipped;

  /// No description provided for @rewardEquippedToast.
  ///
  /// In ko, this message translates to:
  /// **'{name} 스티커를 달았어요'**
  String rewardEquippedToast(String name);

  /// No description provided for @rewardApplyTheme.
  ///
  /// In ko, this message translates to:
  /// **'테마 적용'**
  String get rewardApplyTheme;

  /// No description provided for @rewardThemeApplied.
  ///
  /// In ko, this message translates to:
  /// **'{name} 테마를 적용했어요'**
  String rewardThemeApplied(String name);

  /// No description provided for @rewardInUse.
  ///
  /// In ko, this message translates to:
  /// **'사용 중'**
  String get rewardInUse;

  /// No description provided for @rewardLockedAt.
  ///
  /// In ko, this message translates to:
  /// **'Lv.{level}에 열려요'**
  String rewardLockedAt(int level);

  /// No description provided for @rewardStickers.
  ///
  /// In ko, this message translates to:
  /// **'스티커'**
  String get rewardStickers;

  /// No description provided for @rewardStickersSub.
  ///
  /// In ko, this message translates to:
  /// **'고른 동물이 홈 레벨 카드에 함께 있어요.'**
  String get rewardStickersSub;

  /// No description provided for @rewardThemes.
  ///
  /// In ko, this message translates to:
  /// **'테마 색'**
  String get rewardThemes;

  /// No description provided for @rewardThemesSub.
  ///
  /// In ko, this message translates to:
  /// **'앱 전체 색이 바뀌어요. 설정 > 색 팔레트에서도 고를 수 있어요.'**
  String get rewardThemesSub;

  /// No description provided for @rewardLevelTable.
  ///
  /// In ko, this message translates to:
  /// **'레벨표'**
  String get rewardLevelTable;

  /// No description provided for @rewardLevelRow.
  ///
  /// In ko, this message translates to:
  /// **'Lv.{level} · {xp} XP부터'**
  String rewardLevelRow(int level, int xp);

  /// No description provided for @rewardHowToEarn.
  ///
  /// In ko, this message translates to:
  /// **'XP 얻는 법'**
  String get rewardHowToEarn;

  /// No description provided for @rewardXpRules.
  ///
  /// In ko, this message translates to:
  /// **'기록 1건 +5 · 할 일 완료 +10 · 목표 달성 +100'**
  String get rewardXpRules;

  /// No description provided for @rewardRecordsStat.
  ///
  /// In ko, this message translates to:
  /// **'기록 {n}건'**
  String rewardRecordsStat(int n);

  /// No description provided for @stickerChick.
  ///
  /// In ko, this message translates to:
  /// **'병아리'**
  String get stickerChick;

  /// No description provided for @stickerDog.
  ///
  /// In ko, this message translates to:
  /// **'강아지'**
  String get stickerDog;

  /// No description provided for @stickerCat.
  ///
  /// In ko, this message translates to:
  /// **'고양이'**
  String get stickerCat;

  /// No description provided for @stickerRabbit.
  ///
  /// In ko, this message translates to:
  /// **'토끼'**
  String get stickerRabbit;

  /// No description provided for @stickerBear.
  ///
  /// In ko, this message translates to:
  /// **'곰'**
  String get stickerBear;

  /// No description provided for @stickerFox.
  ///
  /// In ko, this message translates to:
  /// **'여우'**
  String get stickerFox;

  /// No description provided for @stickerPanda.
  ///
  /// In ko, this message translates to:
  /// **'판다'**
  String get stickerPanda;

  /// No description provided for @stickerTiger.
  ///
  /// In ko, this message translates to:
  /// **'호랑이'**
  String get stickerTiger;

  /// No description provided for @paletteViolet.
  ///
  /// In ko, this message translates to:
  /// **'보라'**
  String get paletteViolet;

  /// No description provided for @paletteSky.
  ///
  /// In ko, this message translates to:
  /// **'하늘'**
  String get paletteSky;

  /// No description provided for @paletteSunset.
  ///
  /// In ko, this message translates to:
  /// **'노을'**
  String get paletteSunset;

  /// No description provided for @paletteCherry.
  ///
  /// In ko, this message translates to:
  /// **'체리'**
  String get paletteCherry;

  /// No description provided for @paletteInk.
  ///
  /// In ko, this message translates to:
  /// **'먹'**
  String get paletteInk;

  /// No description provided for @paletteLockedSub.
  ///
  /// In ko, this message translates to:
  /// **'Lv.{level}에 열려요 · 보상'**
  String paletteLockedSub(int level);

  /// No description provided for @planPrefsTitle.
  ///
  /// In ko, this message translates to:
  /// **'계획 조건'**
  String get planPrefsTitle;

  /// No description provided for @planPrefsNone.
  ///
  /// In ko, this message translates to:
  /// **'요일·시간을 정하면 그에 맞춰 다시 나눠요'**
  String get planPrefsNone;

  /// No description provided for @planPrefsEdit.
  ///
  /// In ko, this message translates to:
  /// **'조건 정하기'**
  String get planPrefsEdit;

  /// No description provided for @planPrefsWeekdays.
  ///
  /// In ko, this message translates to:
  /// **'할 수 있는 요일'**
  String get planPrefsWeekdays;

  /// No description provided for @planPrefsStart.
  ///
  /// In ko, this message translates to:
  /// **'시작일'**
  String get planPrefsStart;

  /// No description provided for @planPrefsStartToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘부터'**
  String get planPrefsStartToday;

  /// No description provided for @planPrefsStartFrom.
  ///
  /// In ko, this message translates to:
  /// **'{date}부터'**
  String planPrefsStartFrom(String date);

  /// No description provided for @planPrefsMinutes.
  ///
  /// In ko, this message translates to:
  /// **'하루에 쓸 수 있는 시간'**
  String get planPrefsMinutes;

  /// No description provided for @planPrefsTimeOfDay.
  ///
  /// In ko, this message translates to:
  /// **'하기 좋은 시간대'**
  String get planPrefsTimeOfDay;

  /// No description provided for @planPrefsMorning.
  ///
  /// In ko, this message translates to:
  /// **'아침'**
  String get planPrefsMorning;

  /// No description provided for @planPrefsAfternoon.
  ///
  /// In ko, this message translates to:
  /// **'오후'**
  String get planPrefsAfternoon;

  /// No description provided for @planPrefsEvening.
  ///
  /// In ko, this message translates to:
  /// **'저녁'**
  String get planPrefsEvening;

  /// No description provided for @planPrefsNight.
  ///
  /// In ko, this message translates to:
  /// **'밤'**
  String get planPrefsNight;

  /// No description provided for @planPrefsNote.
  ///
  /// In ko, this message translates to:
  /// **'메모 (예: 주말엔 2시간 가능)'**
  String get planPrefsNote;

  /// No description provided for @planPrefsApply.
  ///
  /// In ko, this message translates to:
  /// **'이 조건으로 다시 나누기'**
  String get planPrefsApply;

  /// No description provided for @planPrefsClear.
  ///
  /// In ko, this message translates to:
  /// **'조건 지우기'**
  String get planPrefsClear;

  /// No description provided for @planPrefsDaily.
  ///
  /// In ko, this message translates to:
  /// **'하루 {time}'**
  String planPrefsDaily(String time);

  /// No description provided for @planMinutes.
  ///
  /// In ko, this message translates to:
  /// **'{n}분'**
  String planMinutes(int n);

  /// No description provided for @planHours.
  ///
  /// In ko, this message translates to:
  /// **'{n}시간'**
  String planHours(int n);

  /// No description provided for @menuButton.
  ///
  /// In ko, this message translates to:
  /// **'메뉴'**
  String get menuButton;

  /// No description provided for @menuSectionCommon.
  ///
  /// In ko, this message translates to:
  /// **'기록하고 돌아보기'**
  String get menuSectionCommon;

  /// No description provided for @menuDiaryDesc.
  ///
  /// In ko, this message translates to:
  /// **'오늘 하루를 한 줄로 남기고 기분을 골라요'**
  String get menuDiaryDesc;

  /// No description provided for @menuChatImportDesc.
  ///
  /// In ko, this message translates to:
  /// **'카톡·DM 캡처나 복사한 대화에서 약속과 지출을 찾아요'**
  String get menuChatImportDesc;

  /// No description provided for @menuReportDesc.
  ///
  /// In ko, this message translates to:
  /// **'지난 한 주의 일정·지출·목표를 정리해 보여 줘요'**
  String get menuReportDesc;

  /// No description provided for @menuSavingAllocDesc.
  ///
  /// In ko, this message translates to:
  /// **'여러 저축 목표에 돈을 어떤 순서와 비율로 나눌지 정해요'**
  String get menuSavingAllocDesc;

  /// No description provided for @menuArchiveDesc.
  ///
  /// In ko, this message translates to:
  /// **'다 이뤘거나 그만둔 목표를 다시 봐요'**
  String get menuArchiveDesc;

  /// No description provided for @menuTodayDesc.
  ///
  /// In ko, this message translates to:
  /// **'달력을 오늘 날짜로 돌려요'**
  String get menuTodayDesc;

  /// No description provided for @photoButton.
  ///
  /// In ko, this message translates to:
  /// **'사진으로 기록'**
  String get photoButton;

  /// No description provided for @photoReading.
  ///
  /// In ko, this message translates to:
  /// **'사진을 읽고 있어요…'**
  String get photoReading;

  /// No description provided for @photoReadFailed.
  ///
  /// In ko, this message translates to:
  /// **'사진을 읽지 못했어요. 다시 시도해 주세요.'**
  String get photoReadFailed;

  /// No description provided for @photoNoText.
  ///
  /// In ko, this message translates to:
  /// **'사진에서 글자를 찾지 못했어요.'**
  String get photoNoText;

  /// No description provided for @photoTake.
  ///
  /// In ko, this message translates to:
  /// **'사진 찍기'**
  String get photoTake;

  /// No description provided for @photoAlbum.
  ///
  /// In ko, this message translates to:
  /// **'앨범에서 고르기'**
  String get photoAlbum;

  /// No description provided for @photoFile.
  ///
  /// In ko, this message translates to:
  /// **'사진·대화 파일 고르기'**
  String get photoFile;

  /// No description provided for @photoPasteCapture.
  ///
  /// In ko, this message translates to:
  /// **'복사한 캡처 붙여넣기'**
  String get photoPasteCapture;

  /// No description provided for @gridFolded.
  ///
  /// In ko, this message translates to:
  /// **'{from}–{to}시 · 일정 없음'**
  String gridFolded(int from, int to);

  /// No description provided for @gridFoldAgain.
  ///
  /// In ko, this message translates to:
  /// **'{from}–{to}시 접기'**
  String gridFoldAgain(int from, int to);

  /// No description provided for @gridZoomIn.
  ///
  /// In ko, this message translates to:
  /// **'시간 칸 넓게'**
  String get gridZoomIn;

  /// No description provided for @gridZoomOut.
  ///
  /// In ko, this message translates to:
  /// **'시간 칸 좁게'**
  String get gridZoomOut;

  /// No description provided for @guideTitle.
  ///
  /// In ko, this message translates to:
  /// **'사용 설명서'**
  String get guideTitle;

  /// No description provided for @guideSkip.
  ///
  /// In ko, this message translates to:
  /// **'건너뛰기'**
  String get guideSkip;

  /// No description provided for @guideNext.
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get guideNext;

  /// No description provided for @guideStart.
  ///
  /// In ko, this message translates to:
  /// **'시작하기'**
  String get guideStart;

  /// No description provided for @guideDone.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get guideDone;

  /// No description provided for @menuGuideDesc.
  ///
  /// In ko, this message translates to:
  /// **'입력창·+·사진·탭을 어떻게 쓰는지 다시 봐요'**
  String get menuGuideDesc;

  /// No description provided for @guideP1Title.
  ///
  /// In ko, this message translates to:
  /// **'D-AI-LY 사용 설명서'**
  String get guideP1Title;

  /// No description provided for @guideP1I1.
  ///
  /// In ko, this message translates to:
  /// **'한 문장이면 기록 끝'**
  String get guideP1I1;

  /// No description provided for @guideP1I1Body.
  ///
  /// In ko, this message translates to:
  /// **'일정·지출·수입·목표·알람을 말하듯 적으면 알아서 나눠 저장해요.'**
  String get guideP1I1Body;

  /// No description provided for @guideP1I2.
  ///
  /// In ko, this message translates to:
  /// **'시험판이에요'**
  String get guideP1I2;

  /// No description provided for @guideP1I2Body.
  ///
  /// In ko, this message translates to:
  /// **'기록은 이 브라우저에만 남아요. 다른 사람에게 보이지 않고, 브라우저 데이터를 지우면 함께 지워져요.'**
  String get guideP1I2Body;

  /// No description provided for @guideP1I3.
  ///
  /// In ko, this message translates to:
  /// **'써 보고 알려 주세요'**
  String get guideP1I3;

  /// No description provided for @guideP1I3Body.
  ///
  /// In ko, this message translates to:
  /// **'불편했던 점이나 이상하게 저장된 기록을 링크를 보낸 사람에게 편하게 알려 주세요.'**
  String get guideP1I3Body;

  /// No description provided for @guideP2Title.
  ///
  /// In ko, this message translates to:
  /// **'아래 입력창에 한 문장'**
  String get guideP2Title;

  /// No description provided for @guideP2I1.
  ///
  /// In ko, this message translates to:
  /// **'일정'**
  String get guideP2I1;

  /// No description provided for @guideP2I1Body.
  ///
  /// In ko, this message translates to:
  /// **'\"내일 오후 3시 치과\", \"매주 화목 7시 수업\"'**
  String get guideP2I1Body;

  /// No description provided for @guideP2I2.
  ///
  /// In ko, this message translates to:
  /// **'돈'**
  String get guideP2I2;

  /// No description provided for @guideP2I2Body.
  ///
  /// In ko, this message translates to:
  /// **'\"점심 김밥 4500원\", \"월급 250만원 들어옴\"'**
  String get guideP2I2Body;

  /// No description provided for @guideP2I3.
  ///
  /// In ko, this message translates to:
  /// **'목표·알람'**
  String get guideP2I3;

  /// No description provided for @guideP2I3Body.
  ///
  /// In ko, this message translates to:
  /// **'\"한 달 동안 책 2권 읽기\", \"내일 7시에 깨워줘\"'**
  String get guideP2I3Body;

  /// No description provided for @guideP2I4.
  ///
  /// In ko, this message translates to:
  /// **'한 번에 여러 개'**
  String get guideP2I4;

  /// No description provided for @guideP2I4Body.
  ///
  /// In ko, this message translates to:
  /// **'\"저녁 7시 강남역 약속, 택시비 12000원\"처럼 써도 둘로 나눠요. 저장 뒤 뜨는 줄의 [되돌리기]·[고치기]로 바로 고칠 수 있어요.'**
  String get guideP2I4Body;

  /// No description provided for @guideP3Title.
  ///
  /// In ko, this message translates to:
  /// **'누르기만으로 넣기'**
  String get guideP3Title;

  /// No description provided for @guideP3I1.
  ///
  /// In ko, this message translates to:
  /// **'+ 버튼'**
  String get guideP3I1;

  /// No description provided for @guideP3I1Body.
  ///
  /// In ko, this message translates to:
  /// **'입력창 왼쪽 +를 누르면 지출·수입·일정·알람·목표 중 하나를 고르고, 분류와 금액·시각을 눌러서 넣어요.'**
  String get guideP3I1Body;

  /// No description provided for @guideP3I2.
  ///
  /// In ko, this message translates to:
  /// **'지금 탭에 맞게'**
  String get guideP3I2;

  /// No description provided for @guideP3I2Body.
  ///
  /// In ko, this message translates to:
  /// **'가계부에서는 지출, 캘린더에서는 일정, 목표에서는 목표로 열려요. 위쪽 칩으로 종류를 바꿔요.'**
  String get guideP3I2Body;

  /// No description provided for @guideP3I3.
  ///
  /// In ko, this message translates to:
  /// **'말로 넣기'**
  String get guideP3I3;

  /// No description provided for @guideP3I3Body.
  ///
  /// In ko, this message translates to:
  /// **'마이크를 누르고 말하면 글자로 받아 같은 길로 저장해요(브라우저가 지원할 때).'**
  String get guideP3I3Body;

  /// No description provided for @guideP4Title.
  ///
  /// In ko, this message translates to:
  /// **'사진과 대화'**
  String get guideP4Title;

  /// No description provided for @guideP4I1.
  ///
  /// In ko, this message translates to:
  /// **'사진 버튼'**
  String get guideP4I1;

  /// No description provided for @guideP4I1Body.
  ///
  /// In ko, this message translates to:
  /// **'입력창의 카메라 버튼으로 영수증, 행사 포스터, 시간표, 카톡·DM 캡처를 고르면 무엇인지 알아서 읽어요.'**
  String get guideP4I1Body;

  /// No description provided for @guideP4I2.
  ///
  /// In ko, this message translates to:
  /// **'사진은 밖으로 안 나가요'**
  String get guideP4I2;

  /// No description provided for @guideP4I2Body.
  ///
  /// In ko, this message translates to:
  /// **'글자는 이 브라우저 안에서 읽고 사진은 서버로 보내지 않아요. 처음 한 번은 인식 엔진을 받느라 몇 초 더 걸려요.'**
  String get guideP4I2Body;

  /// No description provided for @guideP4I3.
  ///
  /// In ko, this message translates to:
  /// **'대화 붙여넣기'**
  String get guideP4I3;

  /// No description provided for @guideP4I3Body.
  ///
  /// In ko, this message translates to:
  /// **'카톡 대화를 복사해 입력창에 붙여 넣고 보내면, 합의한 약속과 나눠 낸 돈만 찾아 보여 줘요.'**
  String get guideP4I3Body;

  /// No description provided for @guideP5Title.
  ///
  /// In ko, this message translates to:
  /// **'네 개의 탭'**
  String get guideP5Title;

  /// No description provided for @guideP5I1.
  ///
  /// In ko, this message translates to:
  /// **'홈'**
  String get guideP5I1;

  /// No description provided for @guideP5I1Body.
  ///
  /// In ko, this message translates to:
  /// **'오늘 일정과 할 일, 레벨과 보상이 있어요. 레벨이 오르면 스티커와 색 테마가 열려요.'**
  String get guideP5I1Body;

  /// No description provided for @guideP5I2.
  ///
  /// In ko, this message translates to:
  /// **'목표'**
  String get guideP5I2;

  /// No description provided for @guideP5I2Body.
  ///
  /// In ko, this message translates to:
  /// **'목표를 만들면 주 단위 할 일로 나눠 줘요. 요일과 하루에 쓸 시간을 정하면 거기에 맞춰요.'**
  String get guideP5I2Body;

  /// No description provided for @guideP5I3.
  ///
  /// In ko, this message translates to:
  /// **'캘린더'**
  String get guideP5I3;

  /// No description provided for @guideP5I3Body.
  ///
  /// In ko, this message translates to:
  /// **'월·주·3일·목록으로 봐요. 일정 없는 새벽·밤은 접히고, 두 손가락이나 돋보기 버튼으로 시간 칸을 넓혀요.'**
  String get guideP5I3Body;

  /// No description provided for @guideP5I4.
  ///
  /// In ko, this message translates to:
  /// **'가계부'**
  String get guideP5I4;

  /// No description provided for @guideP5I4Body.
  ///
  /// In ko, this message translates to:
  /// **'내역·달력·카테고리·주간으로 봐요. 수입·지출 칸을 누르면 그것만 걸러요.'**
  String get guideP5I4Body;

  /// No description provided for @guideP6Title.
  ///
  /// In ko, this message translates to:
  /// **'메뉴와 고치기'**
  String get guideP6Title;

  /// No description provided for @guideP6I1.
  ///
  /// In ko, this message translates to:
  /// **'메뉴'**
  String get guideP6I1;

  /// No description provided for @guideP6I1Body.
  ///
  /// In ko, this message translates to:
  /// **'왼쪽 위 [메뉴]에 하루 한 줄 일기, 주간 회고, 이 사용 설명서가 있어요.'**
  String get guideP6I1Body;

  /// No description provided for @guideP6I2.
  ///
  /// In ko, this message translates to:
  /// **'고치기·지우기'**
  String get guideP6I2;

  /// No description provided for @guideP6I2Body.
  ///
  /// In ko, this message translates to:
  /// **'기록을 누르면 고치고, 옆으로 밀면 지워요. \"치과 4시로 바꿔\"처럼 문장으로 고쳐도 돼요.'**
  String get guideP6I2Body;

  /// No description provided for @guideP6I3.
  ///
  /// In ko, this message translates to:
  /// **'알림·검색·설정'**
  String get guideP6I3;

  /// No description provided for @guideP6I3Body.
  ///
  /// In ko, this message translates to:
  /// **'오른쪽 위 아이콘이에요. 설정에서 테마와 언어를 바꿔요.'**
  String get guideP6I3Body;

  /// No description provided for @coachStepOf.
  ///
  /// In ko, this message translates to:
  /// **'{n} / {total}'**
  String coachStepOf(int n, int total);

  /// No description provided for @coachSkip.
  ///
  /// In ko, this message translates to:
  /// **'건너뛰기'**
  String get coachSkip;

  /// No description provided for @coachNext.
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get coachNext;

  /// No description provided for @coachPrev.
  ///
  /// In ko, this message translates to:
  /// **'이전'**
  String get coachPrev;

  /// No description provided for @coachDone.
  ///
  /// In ko, this message translates to:
  /// **'알겠어요'**
  String get coachDone;

  /// No description provided for @coachReplay.
  ///
  /// In ko, this message translates to:
  /// **'사용법 다시 보기'**
  String get coachReplay;

  /// No description provided for @coachReplayDesc.
  ///
  /// In ko, this message translates to:
  /// **'지금 화면의 입력창 기능을 하나씩 다시 짚어 봐요'**
  String get coachReplayDesc;

  /// No description provided for @introTitle.
  ///
  /// In ko, this message translates to:
  /// **'D-AI-LY에 오신 걸 환영해요'**
  String get introTitle;

  /// No description provided for @introLead.
  ///
  /// In ko, this message translates to:
  /// **'말하듯 적은 한 문장을 일정·가계부·목표로 알아서 정리해 주는 앱이에요.'**
  String get introLead;

  /// No description provided for @introFooter.
  ///
  /// In ko, this message translates to:
  /// **'들어가면 입력창의 기능을 화면에서 하나씩 짚어 드릴게요.'**
  String get introFooter;

  /// No description provided for @coachInputTitle.
  ///
  /// In ko, this message translates to:
  /// **'한 문장으로 기록해요'**
  String get coachInputTitle;

  /// No description provided for @coachInputBody.
  ///
  /// In ko, this message translates to:
  /// **'일정·지출·수입·목표·알람을 말하듯 적고 보내면 알아서 나눠 저장해요. 한 문장에 여러 개를 써도 둘로 나눠요. 저장한 뒤 뜨는 줄의 [되돌리기]로 바로 취소할 수 있어요.'**
  String get coachInputBody;

  /// No description provided for @coachInputEx1.
  ///
  /// In ko, this message translates to:
  /// **'내일 오후 3시 치과'**
  String get coachInputEx1;

  /// No description provided for @coachInputEx2.
  ///
  /// In ko, this message translates to:
  /// **'점심 김밥 4500원, 택시 12000원'**
  String get coachInputEx2;

  /// No description provided for @coachPasteTitle.
  ///
  /// In ko, this message translates to:
  /// **'다른 곳의 문장을 그대로 붙여 넣어도 돼요'**
  String get coachPasteTitle;

  /// No description provided for @coachPasteBody.
  ///
  /// In ko, this message translates to:
  /// **'직접 치지 않아도 돼요. 카톡 대화, 카드 결제 문자, 메모, 메일에서 내용을 복사해 입력창에 붙여 넣고 보내세요. 카톡 대화를 통째로 붙여 넣으면 정한 약속과 나눠 낼 돈만 골라 보여 줘요.'**
  String get coachPasteBody;

  /// No description provided for @coachPlusTitle.
  ///
  /// In ko, this message translates to:
  /// **'+ 빠른 입력'**
  String get coachPlusTitle;

  /// No description provided for @coachPlusBody.
  ///
  /// In ko, this message translates to:
  /// **'글 쓰기가 번거로울 땐 +를 눌러요. 분류를 고르고 금액·시각 버튼만 눌러서 넣어요. 지금 보는 탭에 맞춰 지출·일정·목표로 열리고, 위쪽 칩으로 종류를 바꿔요.'**
  String get coachPlusBody;

  /// No description provided for @coachPhotoTitle.
  ///
  /// In ko, this message translates to:
  /// **'사진으로 기록'**
  String get coachPhotoTitle;

  /// No description provided for @coachPhotoBody.
  ///
  /// In ko, this message translates to:
  /// **'영수증, 시간표·행사 포스터, 카톡·DM 캡처를 고르면 무엇인지 알아보고 읽어요. 글자는 기기 안에서 읽고, 사진은 서버로 보내지 않아요. 처음 한 번은 몇 초 더 걸려요.'**
  String get coachPhotoBody;

  /// No description provided for @coachMicTitle.
  ///
  /// In ko, this message translates to:
  /// **'말로 기록'**
  String get coachMicTitle;

  /// No description provided for @coachMicBody.
  ///
  /// In ko, this message translates to:
  /// **'마이크를 누르고 말하면 받아 적고, 말이 끝나면 바로 보내요. 듣는 중에 다시 누르면 멈춰요. 음성 인식을 지원하는 브라우저(크롬 등)에서 돼요.'**
  String get coachMicBody;

  /// No description provided for @coachGoalsInputTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표도 한 문장으로'**
  String get coachGoalsInputTitle;

  /// No description provided for @coachGoalsInputBody.
  ///
  /// In ko, this message translates to:
  /// **'목표를 적으면 먼저 시작일·마감일·하루에 쓸 시간·요일을 묻고, 그 조건에 맞춰 주 단위 할 일로 나눠 줘요. 나눈 할 일은 고르고 고친 뒤 [확정]을 누르면 목표가 생겨요.'**
  String get coachGoalsInputBody;

  /// No description provided for @coachGoalsInputEx1.
  ///
  /// In ko, this message translates to:
  /// **'3개월 안에 토익 900점'**
  String get coachGoalsInputEx1;

  /// No description provided for @coachGoalsInputEx2.
  ///
  /// In ko, this message translates to:
  /// **'한 달 동안 책 2권 읽기'**
  String get coachGoalsInputEx2;

  /// No description provided for @coachGoalsPlusTitle.
  ///
  /// In ko, this message translates to:
  /// **'+로 목표 만들기'**
  String get coachGoalsPlusTitle;

  /// No description provided for @coachGoalsPlusBody.
  ///
  /// In ko, this message translates to:
  /// **'이 탭에서 +를 누르면 목표 만들기로 열려요. 시험·운동·저축 같은 종류를 고르고 기간과 빈도를 눌러 계획을 만들어요.'**
  String get coachGoalsPlusBody;

  /// No description provided for @coachCalInputTitle.
  ///
  /// In ko, this message translates to:
  /// **'일정은 날짜·시각과 함께'**
  String get coachCalInputTitle;

  /// No description provided for @coachCalInputBody.
  ///
  /// In ko, this message translates to:
  /// **'날짜와 시각을 같이 적으면 캘린더에 넣어요. 매주 반복되는 일정도 한 문장이면 돼요.'**
  String get coachCalInputBody;

  /// No description provided for @coachCalInputEx1.
  ///
  /// In ko, this message translates to:
  /// **'금요일 저녁 7시 강남역 약속'**
  String get coachCalInputEx1;

  /// No description provided for @coachCalInputEx2.
  ///
  /// In ko, this message translates to:
  /// **'매주 화목 7시 수업'**
  String get coachCalInputEx2;

  /// No description provided for @coachCalPhotoTitle.
  ///
  /// In ko, this message translates to:
  /// **'시간표·포스터 사진'**
  String get coachCalPhotoTitle;

  /// No description provided for @coachCalPhotoBody.
  ///
  /// In ko, this message translates to:
  /// **'수업 시간표나 행사 포스터 사진을 고르면 일정을 읽어 미리 보여 줘요. 넣을 것만 골라 저장해요.'**
  String get coachCalPhotoBody;

  /// No description provided for @coachMoneyPlusTitle.
  ///
  /// In ko, this message translates to:
  /// **'누르기만 하는 가계부'**
  String get coachMoneyPlusTitle;

  /// No description provided for @coachMoneyPlusBody.
  ///
  /// In ko, this message translates to:
  /// **'+를 눌러 지출을 기록할 수 있어요. 지출 분류(카테고리)를 고르고 버튼으로 금액을 맞추면 끝이에요.'**
  String get coachMoneyPlusBody;

  /// No description provided for @coachMoneyPhotoTitle.
  ///
  /// In ko, this message translates to:
  /// **'영수증 사진'**
  String get coachMoneyPhotoTitle;

  /// No description provided for @coachMoneyPhotoBody.
  ///
  /// In ko, this message translates to:
  /// **'영수증 사진을 고르면 가게·금액·날짜를 읽어 지출로 기록해요. 카드 결제 문자는 복사해서 입력창에 붙여 넣으면 돼요.'**
  String get coachMoneyPhotoBody;

  /// No description provided for @coachHeroTitle.
  ///
  /// In ko, this message translates to:
  /// **'오늘 요약과 기분'**
  String get coachHeroTitle;

  /// No description provided for @coachHeroBody.
  ///
  /// In ko, this message translates to:
  /// **'시간대 인사 아래에 오늘 일정과 진행 중인 목표 수가 보여요. 습관 목표를 며칠째 이어 가는지, 밀린 할 일이 있는지도 여기에 떠요. 오른쪽 점선 동그라미를 누르면 오늘 기분을 이모지로 남기고, [추이 보기]에서 기분 변화를 볼 수 있어요.'**
  String get coachHeroBody;

  /// No description provided for @coachLevelTitle.
  ///
  /// In ko, this message translates to:
  /// **'레벨과 경험치(XP)'**
  String get coachLevelTitle;

  /// No description provided for @coachLevelBody.
  ///
  /// In ko, this message translates to:
  /// **'일정·지출·수입을 하나 기록하면 5 XP, 할 일을 끝내면 10 XP, 목표를 이루면 100 XP가 쌓여요. 첫 레벨업은 기록 10개면 돼요. 레벨이 오르면 짝수 레벨엔 동물 스티커, 홀수 레벨엔 새 테마 색이 열려요. 카드를 누르면 보상을 보고 스티커를 달거나 테마를 바꿀 수 있어요.'**
  String get coachLevelBody;

  /// No description provided for @coachCalViewTitle.
  ///
  /// In ko, this message translates to:
  /// **'월·주·3일·목록으로 보기'**
  String get coachCalViewTitle;

  /// No description provided for @coachCalViewBody.
  ///
  /// In ko, this message translates to:
  /// **'위 버튼으로 보는 방식을 바꿔요. 월은 한 달 달력에 날마다 일정 제목을, 주·3일은 시간표, 목록은 일정을 날짜순으로 보여 줘요. 일정은 업무·약속 같은 분류마다 색으로 보이고, 메뉴 > 일정 분류와 색에서 색을 바꿔요. 시간표에서는 일정 없는 새벽·밤이 접히고, 두 손가락이나 돋보기 버튼으로 시간 칸을 넓혀요.'**
  String get coachCalViewBody;

  /// No description provided for @coachMoneyViewTitle.
  ///
  /// In ko, this message translates to:
  /// **'내역·달력·카테고리·주간으로 보기'**
  String get coachMoneyViewTitle;

  /// No description provided for @coachMoneyViewBody.
  ///
  /// In ko, this message translates to:
  /// **'위 버튼으로 보는 방식을 바꿔요. 내역은 날짜별 기록, 달력은 날마다 쓴 돈과 들어온 돈, 카테고리는 어디에 얼마 썼는지(누르면 그 내역만), 주간은 주마다 쓴 돈과 가장 많이 쓴 곳을 보여 줘요.'**
  String get coachMoneyViewBody;

  /// No description provided for @coachMoneyFilterTitle.
  ///
  /// In ko, this message translates to:
  /// **'수입·지출만 골라 보기'**
  String get coachMoneyFilterTitle;

  /// No description provided for @coachMoneyFilterBody.
  ///
  /// In ko, this message translates to:
  /// **'수입이나 지출 칸을 누르면 그것만 걸러 보여요. 한 번 더 누르면 다시 전체예요. 맨 위 화살표로 지난달 기록도 볼 수 있어요.'**
  String get coachMoneyFilterBody;

  /// No description provided for @planHoursMinutes.
  ///
  /// In ko, this message translates to:
  /// **'{h}시간 {m}분'**
  String planHoursMinutes(int h, int m);

  /// No description provided for @planCondPeriod.
  ///
  /// In ko, this message translates to:
  /// **'기간'**
  String get planCondPeriod;

  /// No description provided for @planCondNoEnd.
  ///
  /// In ko, this message translates to:
  /// **'마감 없음'**
  String get planCondNoEnd;

  /// No description provided for @planCondEndOn.
  ///
  /// In ko, this message translates to:
  /// **'{date}까지'**
  String planCondEndOn(String date);

  /// No description provided for @planCondWeeks.
  ///
  /// In ko, this message translates to:
  /// **'{n}주'**
  String planCondWeeks(int n);

  /// No description provided for @planCondUnset.
  ///
  /// In ko, this message translates to:
  /// **'정하지 않음'**
  String get planCondUnset;

  /// No description provided for @planCondMinus30.
  ///
  /// In ko, this message translates to:
  /// **'−30분'**
  String get planCondMinus30;

  /// No description provided for @planCondPlus30.
  ///
  /// In ko, this message translates to:
  /// **'+30분'**
  String get planCondPlus30;

  /// No description provided for @planCondPlus1h.
  ///
  /// In ko, this message translates to:
  /// **'+1시간'**
  String get planCondPlus1h;

  /// No description provided for @planCondReset.
  ///
  /// In ko, this message translates to:
  /// **'초기화'**
  String get planCondReset;

  /// No description provided for @planCondLead.
  ///
  /// In ko, this message translates to:
  /// **'\'{title}\' 할 일을 나누기 전에 기간과 쓸 수 있는 시간을 알려 주세요.'**
  String planCondLead(String title);

  /// No description provided for @planCondMake.
  ///
  /// In ko, this message translates to:
  /// **'이 조건으로 할 일 나누기'**
  String get planCondMake;

  /// No description provided for @planCondSkip.
  ///
  /// In ko, this message translates to:
  /// **'조건 없이'**
  String get planCondSkip;

  /// No description provided for @evTeachTitle.
  ///
  /// In ko, this message translates to:
  /// **'다르게 이해했다면 알려 주세요'**
  String get evTeachTitle;

  /// No description provided for @evTeachBody.
  ///
  /// In ko, this message translates to:
  /// **'알려 준 내용은 기억해 두고 다음 입력부터 반영해요. 방금 기록에서 바로잡을 것이 있으면 함께 고쳐요.'**
  String get evTeachBody;

  /// No description provided for @evTeachHint.
  ///
  /// In ko, this message translates to:
  /// **'예: 치과는 오전 10시였어 · 나는 평일 저녁 7시에 운동해'**
  String get evTeachHint;

  /// No description provided for @evTeachSend.
  ///
  /// In ko, this message translates to:
  /// **'알려 주기'**
  String get evTeachSend;

  /// No description provided for @evTeachSaved.
  ///
  /// In ko, this message translates to:
  /// **'기억했어요. 다음 입력부터 이렇게 이해할게요.'**
  String get evTeachSaved;

  /// No description provided for @evTeachMemory.
  ///
  /// In ko, this message translates to:
  /// **'기억하고 있는 것 {n}개'**
  String evTeachMemory(int n);

  /// No description provided for @evTeachForget.
  ///
  /// In ko, this message translates to:
  /// **'잊기'**
  String get evTeachForget;

  /// No description provided for @catAuto.
  ///
  /// In ko, this message translates to:
  /// **'자동'**
  String get catAuto;

  /// No description provided for @catAutoAs.
  ///
  /// In ko, this message translates to:
  /// **'자동 · {name}'**
  String catAutoAs(String name);

  /// No description provided for @catNone.
  ///
  /// In ko, this message translates to:
  /// **'분류 없음'**
  String get catNone;

  /// No description provided for @catEdit.
  ///
  /// In ko, this message translates to:
  /// **'분류·색 고치기'**
  String get catEdit;

  /// No description provided for @catTitle.
  ///
  /// In ko, this message translates to:
  /// **'일정 분류와 색'**
  String get catTitle;

  /// No description provided for @catLead.
  ///
  /// In ko, this message translates to:
  /// **'분류마다 색을 정하면 캘린더에 그 색으로 보여요. 분류를 고르지 않은 일정은 제목으로 짐작해요(회의→업무, 약속·모임→약속, 수업·시험→공부, 운동·병원→건강).'**
  String get catLead;

  /// No description provided for @catPickColor.
  ///
  /// In ko, this message translates to:
  /// **'색 고르기'**
  String get catPickColor;

  /// No description provided for @catDelete.
  ///
  /// In ko, this message translates to:
  /// **'분류 지우기'**
  String get catDelete;

  /// No description provided for @catNewHint.
  ///
  /// In ko, this message translates to:
  /// **'새 분류 이름 (예: 동아리)'**
  String get catNewHint;

  /// No description provided for @catAdd.
  ///
  /// In ko, this message translates to:
  /// **'더하기'**
  String get catAdd;

  /// No description provided for @catFull.
  ///
  /// In ko, this message translates to:
  /// **'분류는 10개까지예요'**
  String get catFull;

  /// No description provided for @menuCatDesc.
  ///
  /// In ko, this message translates to:
  /// **'일정을 업무·약속처럼 나누고 색을 골라 한눈에 구별해요'**
  String get menuCatDesc;

  /// No description provided for @calMoreEvents.
  ///
  /// In ko, this message translates to:
  /// **'+{n}'**
  String calMoreEvents(int n);

  /// No description provided for @catWork.
  ///
  /// In ko, this message translates to:
  /// **'업무'**
  String get catWork;

  /// No description provided for @catSocial.
  ///
  /// In ko, this message translates to:
  /// **'약속'**
  String get catSocial;

  /// No description provided for @catStudy.
  ///
  /// In ko, this message translates to:
  /// **'공부'**
  String get catStudy;

  /// No description provided for @catHealth.
  ///
  /// In ko, this message translates to:
  /// **'건강'**
  String get catHealth;

  /// No description provided for @catPersonal.
  ///
  /// In ko, this message translates to:
  /// **'개인'**
  String get catPersonal;

  /// No description provided for @evSrcUserNote.
  ///
  /// In ko, this message translates to:
  /// **'알려 준 ‘{note}’대로 정했어요'**
  String evSrcUserNote(String note);

  /// No description provided for @evNoteFromUser.
  ///
  /// In ko, this message translates to:
  /// **'알려 준 ‘{note}’대로 시각을 {time}(으)로 정했어요'**
  String evNoteFromUser(String note, String time);

  /// No description provided for @calWeekCopyShort.
  ///
  /// In ko, this message translates to:
  /// **'지난주 가져오기'**
  String get calWeekCopyShort;

  /// No description provided for @evSrcPartOfDay.
  ///
  /// In ko, this message translates to:
  /// **'‘{phrase}’의 기본 시각이에요(새벽 6시, 아침 8시, 점심 12시, 저녁 6시, 밤 9시)'**
  String evSrcPartOfDay(String phrase);

  /// No description provided for @evNotePartOfDay.
  ///
  /// In ko, this message translates to:
  /// **'시각 없이 ‘{word}’이라고만 해서 기본 시각 {time}(으)로 넣었어요'**
  String evNotePartOfDay(String word, String time);

  /// No description provided for @fixAllDay.
  ///
  /// In ko, this message translates to:
  /// **'종일로'**
  String get fixAllDay;

  /// No description provided for @fixAllDayDone.
  ///
  /// In ko, this message translates to:
  /// **'종일 일정으로 바꿨어요'**
  String get fixAllDayDone;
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

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get navHome => '홈';

  @override
  String get navGoals => '목표';

  @override
  String get navCalendar => '캘린더';

  @override
  String get navExpenses => '가계부';

  @override
  String get onbSkip => '건너뛰기';

  @override
  String get onbNext => '다음';

  @override
  String get onbStart => '시작하기';

  @override
  String get onbTitle1 => '한 문장이면 끝';

  @override
  String get onbBody1 => '일정·가계부·목표를 자연어 한 줄로 입력하세요.';

  @override
  String get onbTitle2 => '목표는 코치가 분해';

  @override
  String get onbBody2 => '목표를 주차별 태스크로 나누고 진행을 추적해요.';

  @override
  String get onbTitle3 => '놓치면 살짝 알림';

  @override
  String get onbBody3 => '목표를 한동안 미뤄 두면 코치가 알아채고 부드럽게 다시 시작하도록 도와요.';

  @override
  String get onbTitle4 => '내 데이터는 내 기기에';

  @override
  String get onbBody4 => '기록은 이 기기 안에만 저장하고, AI가 읽기 전에 이름·전화번호 같은 개인 정보를 가려요.';

  @override
  String get setTitle => '설정';

  @override
  String get setTheme => '테마';

  @override
  String get themeLight => '라이트';

  @override
  String get themeDark => '다크';

  @override
  String get themeAuto => '시간 자동';

  @override
  String get setPalette => '테마 색';

  @override
  String get paletteClassic => '기본';

  @override
  String get paletteCoral => '코랄·모카';

  @override
  String get setReplayOnboarding => '온보딩 다시 보기';

  @override
  String get setReplayOnboardingSub => '다음에 앱을 열 때 소개 화면을 다시 보여 줘요';

  @override
  String get setReplayOnboardingDone => '다음에 앱을 열면 소개 화면이 나와요.';

  @override
  String get setAlarms => '맞춘 알람';

  @override
  String get setAlarmsSub => '맞춘 알람을 보고 고치거나 끌 수 있어요';

  @override
  String get setMorningBrief => '아침 브리핑';

  @override
  String get setMorningBriefSub => '오늘 일정·할 일·예산을 아침에 한 줄로 알려 줘요';

  @override
  String get setEveningPrompt => '저녁 한 줄 기록';

  @override
  String get setEveningPromptSub => '저녁에 오늘 쓴 돈이나 한 일을 물어요. 알림에서 바로 답할 수 있어요';

  @override
  String get setBriefTime => '알림 시각';

  @override
  String get setPaymentCapture => '결제 알림으로 자동 기록';

  @override
  String get setPaymentCaptureSub =>
      '카드·페이 앱의 결제 알림에서 금액과 가게를 읽어 가계부에 적어요. 알림 글은 저장하지 않고 기기 밖으로 보내지 않아요';

  @override
  String get setPaymentCaptureOn => '결제 알림을 읽어 가계부에 적고 있어요';

  @override
  String get setPaymentCaptureNeedsAccess => '알림 접근을 허용해야 기록을 시작해요';

  @override
  String get setPaymentCaptureAllow => '알림 접근 허용하기';

  @override
  String get setPaymentCaptureAllowSub => '시스템 설정에서 D-AI-LY 를 켜고 돌아오세요';

  @override
  String get setDeviceCal => '기기 캘린더';

  @override
  String get setDeviceCalShow => '기기 캘린더 일정 보기';

  @override
  String get setDeviceCalShowSub =>
      '휴대폰 캘린더의 일정을 함께 보여 줘요. 읽기만 하고 앱에는 저장하지 않아요';

  @override
  String get setDeviceCalNone => '기기에 캘린더가 없어요';

  @override
  String get setDeviceCalMirror => 'D-AI-LY 일정을 기기 캘린더에도 쓰기';

  @override
  String get setDeviceCalMirrorSub =>
      '켠 뒤 새로 저장한 일정부터 기기 캘린더에도 적어요. 이미 있던 일정은 옮기지 않아요';

  @override
  String get setDeviceCalTarget => '쓸 캘린더';

  @override
  String get setDeviceCalTargetNote => '구글·iCloud 같은 계정 캘린더를 고르면 그 계정으로도 동기화돼요';

  @override
  String get setDeviceCalNoWritable => '쓸 수 있는 기기 캘린더가 없어요';

  @override
  String get setDeviceCalDenied =>
      '캘린더 접근을 허용하지 않아 기기 캘린더를 쓸 수 없어요. 다시 시도하거나 기기 설정에서 D-AI-LY 의 캘린더 접근을 켜 주세요.';

  @override
  String get setDeviceCalRetry => '다시 시도';

  @override
  String get setExport => '데이터 내보내기';

  @override
  String get setExportSub => '모든 데이터를 백업 파일로 저장해요';

  @override
  String setExportDone(String path) {
    return '백업을 저장했어요: $path';
  }

  @override
  String get setImport => '데이터 가져오기';

  @override
  String get setImportSub => '백업 파일로 복원해요. 지금 데이터는 파일 내용으로 바뀌어요';

  @override
  String get setImportConfirmTitle => '데이터 가져오기';

  @override
  String get setImportConfirmBody => '지금 데이터를 백업 파일 내용으로 바꿔요. 계속할까요?';

  @override
  String get setImportDone => '복원했어요.';

  @override
  String get setImportMissing => '백업 파일이 없어요.';

  @override
  String get setExportSubEncrypted => '모든 데이터를 암호화한 백업 파일로 저장해요';

  @override
  String get backupPassTitle => '백업 비밀번호';

  @override
  String get backupPassOn => '설정했어요 · 내보내는 파일을 암호화해요';

  @override
  String get backupPassOff => '설정하지 않았어요 · 내보내는 파일을 암호화하지 않아요';

  @override
  String get backupPassSetTitle => '백업 비밀번호 설정';

  @override
  String get backupPassNew => '새 비밀번호';

  @override
  String get backupPassConfirmField => '비밀번호 확인';

  @override
  String get backupPassTooShort => '4자 이상 입력해 주세요.';

  @override
  String get backupPassMismatch => '비밀번호가 일치하지 않아요.';

  @override
  String get backupPassEnterTitle => '백업 비밀번호 입력';

  @override
  String get backupPassField => '비밀번호';

  @override
  String get backupPassWrong => '비밀번호가 올바르지 않아요.';

  @override
  String get backupPassChange => '변경';

  @override
  String get backupPassClear => '해제';

  @override
  String get backupPassClearConfirm => '백업 비밀번호를 해제할까요? 이후 내보내기는 암호화되지 않아요.';

  @override
  String get backupPassSaved => '백업 비밀번호를 설정했어요.';

  @override
  String get backupPassCleared => '백업 비밀번호를 해제했어요.';

  @override
  String get backupAutoTitle => '자동 백업';

  @override
  String get backupAutoSub =>
      '매일 자동으로 저장하고 최근 7개를 이 기기에 보관해요 · 비밀번호와 상관없이 암호화하지 않아요';

  @override
  String get commonCancel => '취소';

  @override
  String get setDiagnostics => '진단 로그';

  @override
  String get setDiagnosticsSub => '이 기기에 쌓인 오류 기록이에요. 저절로 보내지 않아요';

  @override
  String get setDiagnosticsShare => '내보내기';

  @override
  String get setDiagnosticsClear => '지우기';

  @override
  String get setDiagnosticsEmpty => '기록된 오류가 없어요.\n문제가 생기면 여기에 남아요.';

  @override
  String get draftBadge => '초안';

  @override
  String get setDraftPreview => '온디바이스 선행 초안';

  @override
  String get setDraftPreviewSub =>
      '보내자마자 기기 모델이 먼저 읽어 초안을 보여 줘요. 저장은 서버 응답으로 해요';

  @override
  String get setInputSuggestions => '최근 입력 제안';

  @override
  String get setInputSuggestionsSub =>
      '입력창을 누르면 자주 쓰는 입력을 칩으로 보여 줘요. 기기 기록으로만 계산해요';

  @override
  String get setClipboardSuggest => '복사한 문장 제안';

  @override
  String get setClipboardSuggestSub =>
      '앱으로 돌아오거나 입력창을 누를 때 복사해 둔 일정·지출 문장을 넣을지 물어요. 복사한 문장은 저장하지 않아요';

  @override
  String get learnInputSuggestionsDesc =>
      '입력창에서 저장한 문장을 모아 자주 쓰는 것부터 칩으로 다시 보여 줘요. 설정의 최근 입력 제안과 같은 스위치예요';

  @override
  String learnInputSuggestionsFact(String text, int count) {
    return '\'$text\' · $count번 썼어요';
  }

  @override
  String get a11ySend => '보내기';

  @override
  String get a11yPrevMonth => '이전 달';

  @override
  String get a11yNextMonth => '다음 달';

  @override
  String get a11yPickMonth => '연·월 선택';

  @override
  String get a11yDecreaseWeeks => '기간 1주 줄이기';

  @override
  String get a11yIncreaseWeeks => '기간 1주 늘리기';

  @override
  String get a11yDeleteTask => '태스크 삭제';

  @override
  String get a11yDeleteSubGoal => '하위 목표 삭제';

  @override
  String get a11yDeleteModel => '오프라인 모델 삭제';

  @override
  String get acctSection => '계정';

  @override
  String get acctSignedOut => '로그인하지 않았어요';

  @override
  String get acctGoogle => 'Google로 로그인';

  @override
  String get acctApple => 'Apple로 로그인';

  @override
  String get acctSignOut => '로그아웃';

  @override
  String get acctLinkedNote =>
      '로그아웃해도 이 기기는 계정에 연결된 채 남아요(서버 사용량 집계용). 계정을 삭제하면 연결도 지워져요.';

  @override
  String get setInsightsSync => '상호작용 기록 서버 동기화';

  @override
  String get setInsightsSyncSub =>
      '켠 뒤의 기록만 감정·주제·기능 이름으로 보내요. 입력 문장·금액·제목은 보내지 않고, 끄면 서버 사본을 지워요';

  @override
  String get acctDelete => '계정 삭제';

  @override
  String get acctDeleteConfirm =>
      '서버의 계정 정보(요금제·연결)와 인사이트 동기화 사본을 지우고 로그아웃해요. 이 기기의 일정·가계부 데이터는 지워지지 않아요. 계속할까요?';

  @override
  String get acctDeleteDone => '계정을 삭제했어요.';

  @override
  String get acctSignInFail => '로그인에 실패했어요. 잠시 후 다시 시도해 주세요.';

  @override
  String get acctWhySignIn =>
      '모든 기능은 로그인 없이 쓸 수 있어요. 로그인하면 나중에 나올 프리미엄 기능과 기기 간 동기화를 쓸 수 있고, 개인 데이터는 지금처럼 이 기기 안에만 저장돼요.';

  @override
  String get setBackend => '백엔드 주소';

  @override
  String get setDemoSeed => '시연용 데이터';

  @override
  String get setDemoSeedSub => '시연 준비용으로 일정·지출·목표·기분 한 달 치를 넣거나 지워요';

  @override
  String get setDemoSeedSubSeeded => '시연용 데이터가 들어 있어요';

  @override
  String get setDemoSeedPrompt =>
      '이미 있는 시연용 데이터는 지우고 다시 넣어요. 직접 입력한 기록은 그대로 둬요.';

  @override
  String get setDemoSeedInsert => '넣기';

  @override
  String get setDemoSeedClear => '지우기';

  @override
  String setDemoSeedDone(int n) {
    return '시연용 데이터 $n건을 넣었어요';
  }

  @override
  String get setDemoSeedCleared => '시연용 데이터를 지웠어요';

  @override
  String get usabilityMode => '사용성 측정';

  @override
  String get usabilityModeSub =>
      '전시 부스용이에요. 과제마다 누른 횟수와 걸린 시간을 재고, 기록은 이 기기에만 남아요';

  @override
  String get usabilityResults => '측정 결과';

  @override
  String get usabilityResultsSub => '참가자·과제별 기록과 입력 방식별 평균을 보고 CSV로 내보내요';

  @override
  String get usabilityPanelOpen => '측정 패널 열기';

  @override
  String get usabilityPanelClose => '측정 패널 접기';

  @override
  String get usabilityParticipant => '참가자';

  @override
  String get usabilityNextParticipant => '다음 참가자';

  @override
  String get usabilityEnterParticipant => '직접 입력';

  @override
  String get usabilityParticipantHint => '예: P6';

  @override
  String get usabilityParticipantNeeded => '참가자를 먼저 고르세요';

  @override
  String get usabilityTask => '과제';

  @override
  String get usabilityStart => '시작';

  @override
  String get usabilityStop => '끝내기';

  @override
  String get usabilitySkip => '건너뛰기';

  @override
  String usabilityLive(int taps, int seconds) {
    return '$taps탭 · $seconds초';
  }

  @override
  String usabilityAttemptLine(String method, int taps, String seconds) {
    return '$method · $taps탭 · $seconds초';
  }

  @override
  String get usabilityMethodSentence => '문장';

  @override
  String get usabilityMethodVoice => '음성';

  @override
  String get usabilityMethodQuick => '간편 입력';

  @override
  String get usabilityMethodTile => '자주 쓰는 기록';

  @override
  String get usabilityMethodPhoto => '사진';

  @override
  String get usabilityMethodOther => '기타';

  @override
  String get usabilityMethodNone => '저장 없음';

  @override
  String get usabilityEndSaved => '성공';

  @override
  String get usabilityEndStopped => '중단';

  @override
  String get usabilityEndSkipped => '건너뜀';

  @override
  String get usabilityCorrected => '정정함';

  @override
  String usabilityWrongSaves(int n) {
    return '다른 종류로 $n번 저장';
  }

  @override
  String get usabilityByMethod => '입력 방식별 평균(성공한 시도)';

  @override
  String usabilityStatLine(
    int n,
    String meanTaps,
    String medianTaps,
    String meanSeconds,
    String medianSeconds,
  ) {
    return '$n회 · 탭 평균 $meanTaps(중앙값 $medianTaps) · 평균 $meanSeconds초(중앙값 $medianSeconds초)';
  }

  @override
  String get usabilityByParticipant => '참가자별 기록';

  @override
  String get usabilityEmpty =>
      '아직 측정한 시도가 없어요.\n설정에서 사용성 측정을 켜면 화면에 측정 패널이 떠요.';

  @override
  String get usabilityExport => 'CSV 내보내기';

  @override
  String get usabilityCopy => 'CSV 복사';

  @override
  String get usabilityCopied => 'CSV를 클립보드에 복사했어요';

  @override
  String get usabilityClear => '모두 지우기';

  @override
  String get usabilityClearTitle => '측정 기록을 모두 지울까요?';

  @override
  String get usabilityClearBody =>
      '참가자 목록과 시도 기록이 이 기기에서 지워져요. 남기려면 먼저 CSV로 내보내 두세요.';

  @override
  String get usabilityCleared => '측정 기록을 지웠어요';

  @override
  String get setVersion => '버전';

  @override
  String get greetDawn => '고요한 새벽이에요';

  @override
  String get greetMorning => '좋은 아침이에요';

  @override
  String get greetAfternoon => '활기찬 오후예요';

  @override
  String get greetEvening => '편안한 저녁이에요';

  @override
  String chipTodayEvents(int n) {
    return '오늘 일정 $n';
  }

  @override
  String chipActiveGoals(int n) {
    return '진행 목표 $n';
  }

  @override
  String chipOverdue(int n) {
    return '밀림 $n';
  }

  @override
  String chipStreak(int n) {
    return '연속 $n일';
  }

  @override
  String get homeGoalsSection => '진행 중인 목표';

  @override
  String get homeEmpty => '아래 입력창에 자연어로 일정·가계부·목표를 입력해 보세요.';

  @override
  String get todayCardTitle => '오늘 할 일';

  @override
  String get todayAllDone => '오늘 몫 끝! 잘했어요';

  @override
  String nextTaskPrefix(String title) {
    return '다음: $title';
  }

  @override
  String get overdueMoveToday => '오늘로';

  @override
  String overdueMovedN(int n) {
    return '$n개를 오늘로 옮겼어요';
  }

  @override
  String get xpSuffix => 'XP';

  @override
  String xpToNextLevel(int n) {
    return '다음 레벨까지 $n XP';
  }

  @override
  String get inputHint => '예: 커피 4500원 · 3시 회의';

  @override
  String get inputHintGoals => '예: 토익 900점 목표 만들어줘';

  @override
  String get inputHintCalendar => '예: 금 7시 저녁 약속';

  @override
  String get inputHintExpenses => '예: 점심 9000원';

  @override
  String get voiceStart => '음성 입력';

  @override
  String get voiceStop => '듣기 멈추기';

  @override
  String get voiceListening => '듣고 있어요…';

  @override
  String get voiceUnavailable => '마이크를 쓸 수 없어요';

  @override
  String get voiceNothingHeard => '잘 들리지 않았어요. 다시 말해 주세요';

  @override
  String get clarifyDismiss => '질문 닫기';

  @override
  String get clarifyAnswerHint => '답을 고르거나 직접 입력해 주세요';

  @override
  String clarifyAm(int hour) {
    return '오전 $hour시';
  }

  @override
  String clarifyPm(int hour) {
    return '오후 $hour시';
  }

  @override
  String get clarifyToday => '오늘';

  @override
  String get clarifyTomorrow => '내일';

  @override
  String get clarifyDayAfter => '모레';

  @override
  String get clarifyPickDate => '날짜 고르기';

  @override
  String get clarifyPickTime => '시간 고르기';

  @override
  String get suggestRecent => '최근 입력';

  @override
  String get suggestEdit => '고쳐서 입력';

  @override
  String get suggestHide => '이 제안 숨기기';

  @override
  String get suggestAccept => 'Tab 키로 채우기';

  @override
  String timePatternPrompt(String slot, String what, String amount) {
    return '평소 이 시간쯤 — $slot $what $amount 기록할까요?';
  }

  @override
  String timePatternChip(String slot, String what, String amount) {
    return '$slot $what $amount';
  }

  @override
  String get timePatternChipTooltip => '평소 이 시간쯤 기록해요 · 누르면 바로 기록';

  @override
  String get timePatternRecord => '기록';

  @override
  String get timePatternNotToday => '오늘은 아니에요';

  @override
  String timePatternMuted(int days) {
    return '이 제안은 $days일 동안 쉬어요';
  }

  @override
  String timePatternFact(String day, String time, String what, String amount) {
    return '$day $time쯤 $what $amount';
  }

  @override
  String get learnTimePatternsTitle => '이 시간쯤 기록 제안';

  @override
  String get learnTimePatternsDesc =>
      '평소 같은 시간에 기록하던 지출을 그 시간쯤 홈과 입력창에서 먼저 물어봐요';

  @override
  String get slotMorning => '아침';

  @override
  String get slotLunch => '점심';

  @override
  String get slotAfternoon => '오후';

  @override
  String get slotEvening => '저녁';

  @override
  String get slotNight => '밤';

  @override
  String get dayKindWeekday => '평일';

  @override
  String get dayKindWeekend => '주말';

  @override
  String favoriteOffer(String label, String josa) {
    return '\'$label\'$josa 즐겨찾기로 둘까요?';
  }

  @override
  String get favoriteOfferPin => '두기';

  @override
  String get favoriteOfferNo => '아니요';

  @override
  String get favoriteChipTooltip => '즐겨찾기 · 누르면 바로 저장';

  @override
  String get favoriteAdd => '즐겨찾기에 두기';

  @override
  String get favoriteRemove => '즐겨찾기에서 빼기';

  @override
  String favoriteFact(String label, String josa) {
    return '\'$label\'$josa 즐겨찾기로 뒀어요';
  }

  @override
  String get learnFavoritesTitle => '즐겨찾기 제안';

  @override
  String get learnFavoritesDesc =>
      '같은 입력을 30일 안에 세 번 저장하면 즐겨찾기로 둘지 한 번 물어봐요. 즐겨찾기는 입력창 칩 줄 맨 앞에 별로 보이고, 초기화해도 남아요';

  @override
  String get learnedTitle => 'D-AI-LY가 배운 것';

  @override
  String get learnedHeader => '기기 안 기록으로만 배우고, 서버로 보내지 않아요.';

  @override
  String get learnedSectionInput => '입력 습관';

  @override
  String get learnedSectionMoney => '가계부';

  @override
  String get learnedSectionSchedule => '일정';

  @override
  String get learnedEmpty => '아직 배운 게 없어요. 쓰다 보면 여기에 쌓여요.';

  @override
  String get learnedOffNote => '꺼 뒀어요. 배운 것은 남아 있고, 다시 켜면 써요.';

  @override
  String get learnedReset => '처음부터 다시 배우기';

  @override
  String get learnedResetConfirmTitle => '처음부터 다시 배울까요?';

  @override
  String learnedResetConfirmBody(String title) {
    return '지금까지 \'$title\'에서 배운 것을 잊고 지금부터 다시 배워요. 적어 둔 기록은 지우지 않아요.';
  }

  @override
  String get learnedResetAction => '다시 배우기';

  @override
  String learnedResetDone(String title) {
    return '\'$title\' 학습을 처음부터 다시 시작했어요';
  }

  @override
  String get learnedSettingsSub => '기기 안 기록으로 배운 것을 보고, 끄거나 다시 배우게 해요';

  @override
  String learnedSettingsCount(int count) {
    return '$count가지를 배우는 중';
  }

  @override
  String get learnedSettingsAllOff => '모두 꺼 뒀어요';

  @override
  String get learnedViewLink => '배운 것 보기';

  @override
  String clipboardOffer(String text) {
    return '복사한 문장: \'$text\'';
  }

  @override
  String get clipboardInsert => '넣기';

  @override
  String get clipboardDismiss => '닫기';

  @override
  String shareOffer(String text) {
    return '공유한 문장: \'$text\'';
  }

  @override
  String get shareImageReceipt => '영수증으로 읽기';

  @override
  String get shareImageSchedule => '일정 사진으로 읽기';

  @override
  String get moodDialogTitle => '오늘 기분은 어때요?';

  @override
  String get moodLogButton => '오늘 기분 기록';

  @override
  String get moodTrend => '추이 보기';

  @override
  String get commonEdit => '수정';

  @override
  String get commonDelete => '삭제';

  @override
  String get commonSave => '저장';

  @override
  String get commonClose => '닫기';

  @override
  String get typeHabit => '습관';

  @override
  String get typeSaving => '저축';

  @override
  String get typeProject => '프로젝트';

  @override
  String amountWon(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return '$nString원';
  }

  @override
  String loadFailed(String e) {
    return '불러오지 못했어요: $e';
  }

  @override
  String get goalsTitle => '목표';

  @override
  String get goalsEmptyTitle => '아직 목표가 없어요';

  @override
  String get goalsEmptySub =>
      '아래 입력창에 입력해 보세요.\n예: \"3개월 안에 자격증 따기\"\n\"12월까지 300만원 모으기\"';

  @override
  String get emptyCtaAddGoal => '첫 목표 만들기';

  @override
  String get goalQuickTitle => '어떤 목표인가요?';

  @override
  String get goalQuickManual => '직접 입력';

  @override
  String get goalKindExam => '시험·자격증';

  @override
  String get goalKindWorkout => '운동 습관';

  @override
  String get goalKindStudy => '공부 습관';

  @override
  String get goalKindReading => '독서';

  @override
  String get goalQuickBack => '목표 다시 고르기';

  @override
  String get goalQuickTitleLabel => '목표 이름';

  @override
  String goalQuickPeriod(int weeks, String date) {
    return '$weeks주 · $date까지';
  }

  @override
  String get goalQuickPeriodLabel => '기간';

  @override
  String goalWeeks(int n) {
    return '$n주';
  }

  @override
  String get goalQuickScoreLabel => '목표 점수';

  @override
  String goalScore(int n) {
    return '$n점';
  }

  @override
  String get goalToeicName => '토익';

  @override
  String goalTitleScore(String name, int score) {
    return '$name $score점';
  }

  @override
  String get goalQuickFreqLabel => '빈도';

  @override
  String get goalFreqDaily => '매일';

  @override
  String goalFreqWeekly(int n) {
    return '주 $n회';
  }

  @override
  String get goalQuickAmountLabel => '한 번에';

  @override
  String goalAmountPages(int n) {
    return '$n쪽';
  }

  @override
  String goalAmountChapters(int n) {
    return '$n장';
  }

  @override
  String get goalActWorkout => '운동';

  @override
  String get goalActStudy => '공부';

  @override
  String get goalActReading => '독서';

  @override
  String goalTitleHabit(String freq, String amount, String activity) {
    return '$freq $amount $activity';
  }

  @override
  String get goalTitleExam => '시험 준비';

  @override
  String get goalTitleProject => '프로젝트 완성';

  @override
  String get goalQuickPurposeLabel => '목적';

  @override
  String get goalPurposeTrip => '여행';

  @override
  String get goalPurposeEmergency => '비상금';

  @override
  String get goalPurposeGadget => '전자기기';

  @override
  String get goalPurposeGift => '선물';

  @override
  String get goalPurposeOther => '기타';

  @override
  String get goalSavingTrip => '여행 자금';

  @override
  String get goalSavingEmergency => '비상금';

  @override
  String get goalSavingGadget => '전자기기 자금';

  @override
  String get goalSavingGift => '선물 자금';

  @override
  String goalTitleSaving(String purpose, String amount) {
    return '$purpose $amount';
  }

  @override
  String goalTitleSaveAmount(String amount) {
    return '$amount 모으기';
  }

  @override
  String get goalQuickPickAmount => '금액 고르기';

  @override
  String get goalQuickMakePlan => '계획 만들기';

  @override
  String get goalQuickPlanning => '계획을 만드는 중…';

  @override
  String get goalQuickNeedAmount => '목표 금액을 골라 주세요';

  @override
  String get goalQuickOffline => '오프라인이라 계획을 만들 수 없어요. 연결되면 다시 눌러 주세요.';

  @override
  String get goalQuickWithoutPlan => '계획 없이 만들기';

  @override
  String goalQuickCreated(String title) {
    return '$title 목표를 만들었어요';
  }

  @override
  String get goalCreateUndone => '목표 만들기를 되돌렸어요';

  @override
  String get tooltipSavingAlloc => '저축 배분';

  @override
  String get tooltipArchive => '아카이브';

  @override
  String get tooltipAddGoal => '목표 추가';

  @override
  String get tooltipNudge => '알림';

  @override
  String get tooltipSearch => '검색';

  @override
  String get tooltipSettings => '설정';

  @override
  String get editGoal => '목표 수정';

  @override
  String get deadlineNone => '마감일 없음';

  @override
  String get pickDeadline => '마감일 선택';

  @override
  String get taskEmpty => '확정된 태스크가 없어요.';

  @override
  String get abandon => '포기';

  @override
  String get goalOpen => '자세히 보기';

  @override
  String get goalAbandoned => '목표를 포기했어요.';

  @override
  String get goalDeleteConfirmTitle => '목표 삭제';

  @override
  String goalDeleteConfirmBody(String title) {
    return '\'$title\' 목표를 지울까요?';
  }

  @override
  String goalDeleteConfirmTasks(int count) {
    return '할 일 $count개도 함께 지워요.';
  }

  @override
  String get goalDeleted => '목표를 지웠어요.';

  @override
  String get reschedule => '재조정';

  @override
  String get savingDeposit => '입금';

  @override
  String get savingDepositNotSplit => '자동으로 나누지 않았어요. 하위 목표를 눌러 직접 입금해 주세요.';

  @override
  String get savingDepositFull => '이미 목표 금액을 다 모았어요.';

  @override
  String get savingSubBtn => '하위';

  @override
  String get addSubGoal => '하위 목표 추가';

  @override
  String get subTitleHint => '제목 (예: 항공)';

  @override
  String get targetAmount => '목표 금액';

  @override
  String get ratioWeight => '비율 가중치';

  @override
  String get amountLabel => '금액';

  @override
  String taskLoadError(String e) {
    return '태스크를 불러오지 못했어요: $e';
  }

  @override
  String recommendedTasks(int n) {
    return '추천 태스크 ($n주)';
  }

  @override
  String confirmCount(int n) {
    return '$n개 확정';
  }

  @override
  String weekN(String n) {
    return '$n주차';
  }

  @override
  String get rescheduleTitle => '목표 재조정';

  @override
  String get modeRedistribute => '재분배';

  @override
  String get modeSprint => '집중';

  @override
  String get modeExtend => '연장';

  @override
  String get extendPrefix => '연장: ';

  @override
  String weeksN(int n) {
    return '$n주';
  }

  @override
  String proposalN(int n) {
    return '재조정 안 ($n개)';
  }

  @override
  String get previewBtn => '미리보기';

  @override
  String get applyBtn => '적용';

  @override
  String applyFailed(String e) {
    return '적용에 실패했어요: $e';
  }

  @override
  String get rescheduleFailed => '재조정 안을 받지 못했어요.';

  @override
  String get calTitle => '캘린더';

  @override
  String get tooltipAddEvent => '일정 추가';

  @override
  String get calDayEmpty => '이 날 일정이 없어요.';

  @override
  String get calJumpToday => '오늘로 이동';

  @override
  String get calTodayLabel => '오늘';

  @override
  String get calAddForDay => '이 날에 일정 추가';

  @override
  String get editEvent => '일정 수정';

  @override
  String get titleLabel => '제목';

  @override
  String get weekdaysNarrow => '일,월,화,수,목,금,토';

  @override
  String get addEventTitle => '일정 추가';

  @override
  String get titleRequired => '제목 (필수)';

  @override
  String get repeatNone => '반복 없음';

  @override
  String get repeatDaily => '매일';

  @override
  String get repeatWeekly => '매주';

  @override
  String get repeatMonthly => '매월';

  @override
  String get enterTitle => '제목을 입력해 주세요.';

  @override
  String get calAlarmToggle => '알림';

  @override
  String get calClearTime => '시간 지우기';

  @override
  String get eventEndTime => '끝 시각';

  @override
  String get eventEndBeforeStart => '끝 시각은 시작보다 늦어야 해요';

  @override
  String eventUsualLength(String length) {
    return '평소 $length';
  }

  @override
  String get quickEventTitle => '무슨 일정인가요?';

  @override
  String get quickEventTypeTitle => '직접 입력';

  @override
  String get quickEventTitleHint => '일정 제목';

  @override
  String get quickEventNext => '다음';

  @override
  String get quickEventBackToTitles => '제목 다시 고르기';

  @override
  String get quickEventPickDate => '날짜 고르기';

  @override
  String get quickEventAm => '오전';

  @override
  String get quickEventPm => '오후';

  @override
  String quickEventHourAm(int h) {
    return '오전 $h시';
  }

  @override
  String quickEventHourPm(int h) {
    return '오후 $h시';
  }

  @override
  String quickEventSaved(String title) {
    return '$title 일정을 저장했어요';
  }

  @override
  String get quickEventUndone => '일정 저장을 되돌렸어요';

  @override
  String get eventTemplateMeeting => '회의';

  @override
  String get eventTemplateAppointment => '약속';

  @override
  String get eventTemplateMeal => '식사';

  @override
  String get eventTemplateWorkout => '운동';

  @override
  String get eventTemplateHospital => '병원';

  @override
  String get eventTemplateLesson => '수업';

  @override
  String get eventTemplateStudy => '공부';

  @override
  String get eventTemplateBirthday => '생일';

  @override
  String get eventTemplateTrip => '여행';

  @override
  String get eventTemplateBeauty => '미용';

  @override
  String get eventTemplateShopping => '쇼핑';

  @override
  String get eventTemplateOther => '기타';

  @override
  String get quickAlarmTitle => '무슨 알람인가요?';

  @override
  String get quickAlarmTypeLabel => '직접 입력';

  @override
  String get quickAlarmLabelHint => '알람 이름';

  @override
  String get quickAlarmBackToLabels => '이름 다시 고르기';

  @override
  String quickAlarmInMinutes(int n) {
    return '$n분 뒤';
  }

  @override
  String get quickAlarmInOneHour => '1시간 뒤';

  @override
  String get quickAlarmPickTime => '시각 고르기';

  @override
  String get quickAlarmMinuteRow => '분';

  @override
  String quickAlarmMinute(int m) {
    return '$m분';
  }

  @override
  String get quickAlarmOnTheHour => '정각';

  @override
  String get quickAlarmOnce => '한 번';

  @override
  String get quickAlarmWeekdays => '평일';

  @override
  String get quickAlarmWeekend => '주말';

  @override
  String get quickAlarmPickDays => '요일 고르기';

  @override
  String get quickAlarmNeedTime => '시각을 골라 주세요';

  @override
  String get quickAlarmNeedDays => '요일을 골라 주세요';

  @override
  String get quickAlarmSave => '맞추기';

  @override
  String get quickAlarmReplace => '바꾸기';

  @override
  String quickAlarmSet(String when, String label) {
    return '$when $label 알람을 맞췄어요';
  }

  @override
  String get quickAlarmExists => '이미 맞춰 둔 알람이에요';

  @override
  String get quickAlarmRestoredOld => '원래 알람으로 되돌렸어요';

  @override
  String get alarmTemplateWake => '기상';

  @override
  String get alarmTemplateMedicine => '약 먹기';

  @override
  String get alarmTemplateLeave => '출발';

  @override
  String get alarmTemplateWater => '물 마시기';

  @override
  String get alarmTemplateWorkout => '운동';

  @override
  String get alarmTemplateStudy => '공부';

  @override
  String get alarmTemplateMeeting => '회의';

  @override
  String get alarmTemplateOther => '기타';

  @override
  String alarmMonthlyOn(int day, String time) {
    return '매달 $day일 $time';
  }

  @override
  String get calEventMenu => '일정 메뉴';

  @override
  String get calDeleteConfirmTitle => '일정 삭제';

  @override
  String calDeleteConfirmBody(String title) {
    return '\'$title\' 일정을 지울까요?';
  }

  @override
  String get calDeleted => '일정을 지웠어요.';

  @override
  String get calMoved => '일정을 옮겼어요.';

  @override
  String get calMovedTomorrow => '내일로 옮겼어요.';

  @override
  String get calCopyTomorrow => '내일 같은 시간에 하나 더';

  @override
  String get calCopyNextWeek => '다음 주 같은 시간에 하나 더';

  @override
  String get calCopiedTomorrow => '내일 같은 시간에 하나 더 넣었어요.';

  @override
  String get calCopiedNextWeek => '다음 주 같은 시간에 하나 더 넣었어요.';

  @override
  String get calWeekCopy => '지난주 일정 가져오기';

  @override
  String calWeekCopyHint(String from, String to) {
    return '$from 일정을 $to에 같은 요일·시각으로 넣어요.';
  }

  @override
  String get calWeekCopyExists => '이미 있어요';

  @override
  String get calWeekCopySelectAll => '모두 선택';

  @override
  String get calWeekCopySelectNone => '모두 해제';

  @override
  String calWeekCopySave(int count) {
    return '$count개 가져오기';
  }

  @override
  String calWeekCopyDone(int count) {
    return '일정 $count개를 가져왔어요';
  }

  @override
  String get calWeekCopyUndone => '일정 가져오기를 되돌렸어요';

  @override
  String get calWeekCopyNone => '지난주에 가져올 일정이 없어요';

  @override
  String get calWeekCopyAllThere => '지난주 일정이 이미 다 있어요';

  @override
  String get calDeviceSource => '기기 캘린더';

  @override
  String get calDeviceNote => '기기 캘린더 일정이에요. 고치거나 지우려면 캘린더 앱에서 열어 주세요.';

  @override
  String get calDeviceOpen => '캘린더 앱에서 열기';

  @override
  String get calDeviceOpenFailed => '캘린더 앱을 열 수 없어요.';

  @override
  String get commonUndo => '되돌리기';

  @override
  String expensesTitleOf(String month) {
    return '가계부 · $month';
  }

  @override
  String get tooltipScan => '영수증 스캔';

  @override
  String get incomeLabel => '수입';

  @override
  String get expenseLabel => '지출';

  @override
  String get balanceLabel => '잔액';

  @override
  String get categorySection => '카테고리별 지출';

  @override
  String get expenseListSection => '지출 내역';

  @override
  String get expensesEmpty => '이번 달 지출이 없어요.';

  @override
  String get editExpense => '지출 수정';

  @override
  String get merchantLabel => '사용처';

  @override
  String get ocrUnsupported => '이 기기에서는 영수증 스캔을 쓸 수 없어요.';

  @override
  String get ocrFailed => '영수증 인식에 실패했어요.';

  @override
  String get ocrLanguagePackMissing =>
      '한국어 OCR 언어 팩이 없어요. 설정 > 시간 및 언어 > 언어 및 지역에서 한국어를 추가해 주세요.';

  @override
  String get ocrProcessed => '영수증을 처리했어요.';

  @override
  String get expenseSourceOcr => '영수증 인식';

  @override
  String get expenseSourcePayment => '결제 알림';

  @override
  String paymentCapturedOne(String merchant, String amount) {
    return '결제 알림으로 $merchant $amount을 적었어요';
  }

  @override
  String paymentCapturedMany(int n) {
    return '결제 알림으로 지출 $n건을 적었어요';
  }

  @override
  String paymentCapturedNotif(int n) {
    return '자동으로 적은 지출 $n건';
  }

  @override
  String get addExpenseTitle => '지출 추가';

  @override
  String get amountRequired => '금액 (필수)';

  @override
  String get categoryHintExpense => '분류 (예: 식비)';

  @override
  String get categoryLabel => '분류';

  @override
  String get categoryCustom => '직접 입력';

  @override
  String get categoryCustomHint => '분류 이름';

  @override
  String get recurringMonthlyExpense => '매월 정기 지출';

  @override
  String get recurDayLabel => '매월 반복일 (1~31)';

  @override
  String get invalidRecurDay => '1~31 사이의 날짜를 입력해 주세요.';

  @override
  String get invalidAmount => '금액을 올바르게 입력해 주세요.';

  @override
  String get addIncomeTitle => '수입 추가';

  @override
  String get categoryHintIncome => '분류 (예: 월급)';

  @override
  String get editIncome => '수입 수정';

  @override
  String get wonSuffix => '원';

  @override
  String get moneyDeleteConfirmTitle => '내역 삭제';

  @override
  String moneyDeleteConfirmBody(String label, String amount) {
    return '\'$label\' $amount 내역을 지울까요?';
  }

  @override
  String incomeEditSavingNote(String amount) {
    return '금액을 바꾸면 저축 목표에 넣은 $amount도 다시 나눠요';
  }

  @override
  String incomeSavingReallocated(String before, String after) {
    return '저축 목표 배분을 $before에서 $after으로 바꿨어요';
  }

  @override
  String moneyDeleteSavingNote(String amount) {
    return '이 수입으로 저축 목표에 넣은 $amount도 함께 빠져요.';
  }

  @override
  String get expenseDeleted => '지출을 지웠어요.';

  @override
  String get incomeDeleted => '수입을 지웠어요.';

  @override
  String get moneyRepeatToday => '오늘 다시 기록';

  @override
  String get frequentMoneyTitle => '자주 쓰는 기록';

  @override
  String get frequentMoneyHide => '숨기기';

  @override
  String get frequentMoneyMenuHint => '묶음 만들기 · 숨기기';

  @override
  String get frequentMoneyLearnTitle => '자주 쓰는 기록';

  @override
  String get frequentMoneyLearnDesc =>
      '최근 두 달 동안 두 번 이상 적은 지출·수입을 가계부 위에 타일로 띄워요. 한 번 누르면 오늘 날짜로 기록해요.';

  @override
  String frequentMoneyFact(String label, String amount, int count) {
    return '$label $amount · $count번';
  }

  @override
  String get routineLearnTitle => '함께 적는 기록';

  @override
  String get routineLearnDesc =>
      '같은 날 두 시간 안에 같이 적는 지출이 30일 동안 사흘 이상 보이면, 한 번에 적는 묶음으로 둘지 물어봐요. 묶음은 \'자주 쓰는 기록\' 맨 앞에 보이고, 초기화해도 남아요.';

  @override
  String routineAutoName(String slot) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'morning': '아침 묶음',
      'lunch': '점심 묶음',
      'afternoon': '오후 묶음',
      'evening': '저녁 묶음',
      'other': '밤 묶음',
    });
    return '$_temp0';
  }

  @override
  String routineOffer(String slot, String items) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'morning': '아침마다',
      'lunch': '점심마다',
      'afternoon': '오후마다',
      'evening': '저녁마다',
      'other': '밤마다',
    });
    return '$_temp0 $items을 같이 적으시네요. 한 번에 적는 묶음으로 둘까요?';
  }

  @override
  String routineItemsTwo(String first, String second) {
    return '$first과 $second';
  }

  @override
  String routineItemsThree(String first, String second, String third) {
    return '$first, $second과 $third';
  }

  @override
  String get routineOfferKeep => '두기';

  @override
  String get routineOfferNo => '아니요';

  @override
  String get routineDeclined => '이 묶음은 다시 묻지 않을게요';

  @override
  String routineCreated(String name, String josa) {
    return '$name$josa 만들었어요';
  }

  @override
  String routineTileSummary(String amount, int count) {
    return '$amount · $count건';
  }

  @override
  String routineRecorded(String name, int count) {
    return '$name $count건을 기록했어요';
  }

  @override
  String get routineMenuHint => '이름 바꾸기 · 묶음 풀기';

  @override
  String get routineRename => '이름 바꾸기';

  @override
  String get routineNameLabel => '묶음 이름';

  @override
  String get routineUnbundle => '묶음 풀기';

  @override
  String routineUnbundled(String name, String josa) {
    return '$name$josa 풀었어요';
  }

  @override
  String get routineMake => '묶음 만들기';

  @override
  String get routineMakeHint => '한 번에 적을 기록을 2~5개 골라요';

  @override
  String routineFact(String name, String items) {
    return '$name: $items';
  }

  @override
  String routineFactSeen(String slot, String items) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'morning': '아침마다',
      'lunch': '점심마다',
      'afternoon': '오후마다',
      'evening': '저녁마다',
      'other': '밤마다',
    });
    return '$_temp0 같이 적어요: $items';
  }

  @override
  String get recurringMonthlyIncome => '매월 정기 수입';

  @override
  String get recurringLearnTitle => '매달 반복 찾기';

  @override
  String get recurringLearnDesc =>
      '같은 돈이 매달 비슷한 날에 나가거나 들어오면 매달 반복으로 등록하자고 물어봐요.';

  @override
  String recurringSuggestExpense(String name, String amount, int day) {
    return '$name $amount이 매달 $day일쯤 나가요. 매달 반복으로 등록할까요?';
  }

  @override
  String recurringSuggestIncome(String name, String amount, int day) {
    return '$name $amount이 매달 $day일쯤 들어와요. 매달 반복으로 등록할까요?';
  }

  @override
  String get recurringRegister => '등록';

  @override
  String get recurringDecline => '아니요';

  @override
  String recurringRegistered(int day, String name, String amount) {
    return '매달 $day일 $name $amount을 반복으로 등록했어요';
  }

  @override
  String get recurringRegisterUndone => '반복 등록을 되돌렸어요';

  @override
  String get recurringDeclined => '이 반복은 다시 묻지 않을게요';

  @override
  String recurringFactRegistered(int day, String name, String amount) {
    return '매달 $day일 $name $amount (등록함)';
  }

  @override
  String recurringFactSuggested(int day, String name, String amount) {
    return '매달 $day일쯤 $name $amount (물어보는 중)';
  }

  @override
  String get recurringEventLearnTitle => '매주 반복 일정 찾기';

  @override
  String get recurringEventLearnDesc =>
      '같은 일정을 몇 주째 같은 요일·같은 시각에 넣으면 매주 반복으로 바꾸자고 물어봐요.';

  @override
  String recurringEventWhen(String weekday, String time) {
    return '매주 $weekday $time';
  }

  @override
  String recurringEventWhenAllDay(String weekday) {
    return '매주 $weekday';
  }

  @override
  String recurringEventSuggest(String when, String title) {
    return '$when $title — 매주 반복으로 바꿀까요?';
  }

  @override
  String get recurringEventConvert => '바꾸기';

  @override
  String recurringEventConverted(String title, String when) {
    return '$title 일정을 $when 반복으로 바꿨어요';
  }

  @override
  String get recurringEventConvertUndone => '매주 반복을 되돌렸어요';

  @override
  String get recurringEventDeclined => '이 일정은 다시 묻지 않을게요';

  @override
  String recurringEventFactConverted(String when, String title) {
    return '$when $title (반복으로 바꿈)';
  }

  @override
  String recurringEventFactSuggested(String when, String title) {
    return '$when $title (물어보는 중)';
  }

  @override
  String get todayLabel => '오늘';

  @override
  String get yesterdayLabel => '어제';

  @override
  String get dayBeforeYesterdayLabel => '그제';

  @override
  String get tomorrowLabel => '내일';

  @override
  String get dayAfterTomorrowLabel => '모레';

  @override
  String dateHeaderMd(int m, int d) {
    return '$m월 $d일';
  }

  @override
  String vsLastMonth(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return '지난달 대비 $nString원';
  }

  @override
  String get quickAdd10k => '+1만';

  @override
  String get quickAdd50k => '+5만';

  @override
  String get quickAdd100k => '+10만';

  @override
  String get quickEntry => '간편 입력';

  @override
  String get shortcutExpense => '지출 기록';

  @override
  String get shortcutEvent => '일정 추가';

  @override
  String get shortcutSearch => '검색';

  @override
  String get quickExpenseTitle => '어디에 썼나요?';

  @override
  String get quickIncomeTitle => '어디서 들어왔나요?';

  @override
  String get quickEditCategories => '분류 편집';

  @override
  String get quickDetailEntry => '자세히 입력';

  @override
  String get quickBackToCategories => '분류 다시 고르기';

  @override
  String get quickChangeDate => '날짜 바꾸기';

  @override
  String get quickPickDate => '날짜 고르기…';

  @override
  String quickAmountLabel(String amount) {
    return '금액 $amount';
  }

  @override
  String get quickFrequentAmounts => '자주 쓴 금액';

  @override
  String quickAddAmount(String amount) {
    return '$amount 더하기';
  }

  @override
  String get quickMemoHintExpense => '무엇에 썼나요? (선택)';

  @override
  String get quickMemoHintIncome => '메모 (선택)';

  @override
  String get incomeMemoLabel => '메모 (선택)';

  @override
  String get quickBackspace => '한 자리 지우기';

  @override
  String get quickClearAmount => '모두 지우기';

  @override
  String quickSaveButton(String amount) {
    return '$amount 기록하기';
  }

  @override
  String get quickEnterAmount => '금액을 입력해 주세요';

  @override
  String quickSaved(String label, String amount) {
    return '$label $amount을 기록했어요';
  }

  @override
  String get quickVisibleSection => '보이는 분류';

  @override
  String get quickVisibleHint => '끌어서 순서를 바꿀 수 있어요';

  @override
  String get quickAutoOrder => '쓰는 시간에 맞춰 첫 줄 자동 정렬';

  @override
  String get quickAutoOrderHint => '첫 줄 네 칸 안에서, 지금 시간에 자주 쓰는 분류를 앞에 둬요';

  @override
  String get quickAddSection => '분류 더하기';

  @override
  String get quickAddHint => '누르면 보이는 분류 끝에 더하고, 다시 누르면 빼요';

  @override
  String get quickResetDefaults => '기본으로 되돌리기';

  @override
  String quickRemoveCategory(String label) {
    return '$label 빼기';
  }

  @override
  String quickReorder(String label) {
    return '$label 순서 바꾸기';
  }

  @override
  String get quickMoveUp => '위로 옮기기';

  @override
  String get quickMoveDown => '아래로 옮기기';

  @override
  String get quickKeepOne => '분류는 하나 이상 남겨야 해요';

  @override
  String get quickGroupFood => '식생활';

  @override
  String get quickGroupTransport => '교통·차량';

  @override
  String get quickGroupShopping => '쇼핑';

  @override
  String get quickGroupHome => '주거·통신';

  @override
  String get quickGroupHealth => '건강';

  @override
  String get quickGroupLeisure => '여가';

  @override
  String get quickGroupEducation => '교육';

  @override
  String get quickGroupRelations => '관계';

  @override
  String get quickGroupWork => '근로';

  @override
  String get quickGroupGifts => '용돈·선물';

  @override
  String get quickGroupFinance => '금융';

  @override
  String get quickOrderLearnTitle => '간편 입력 분류 순서';

  @override
  String get quickOrderLearnDesc => '지금 시간에 자주 쓰는 분류를 간편 입력 첫 줄 앞에 둬요';

  @override
  String get quickOrderSlotMorning => '아침';

  @override
  String get quickOrderSlotLunch => '점심';

  @override
  String get quickOrderSlotAfternoon => '오후';

  @override
  String get quickOrderSlotEvening => '저녁';

  @override
  String get quickOrderSlotNight => '밤';

  @override
  String get quickOrderWeekdays => '평일';

  @override
  String get quickOrderWeekends => '주말';

  @override
  String quickOrderSlotPair(String slots, String category) {
    return '$slots에는 $category';
  }

  @override
  String quickOrderFact(String days, String pairs) {
    return '$days $pairs 첫 줄 앞에 둬요';
  }

  @override
  String quickOrderFactIncome(String days, String pairs) {
    return '수입은 $days $pairs 첫 줄 앞에 둬요';
  }

  @override
  String get amountStepsLearnTitle => '금액 버튼';

  @override
  String get amountStepsLearnDesc => '분류마다 자주 쓰는 금액에 맞춰 간편 입력의 금액 버튼을 바꿔요';

  @override
  String amountStepsFact(String category, String amount, String steps) {
    return '$category 보통 $amount, 금액 버튼은 $steps';
  }

  @override
  String get memoSuggestLearnTitle => '메모 자동 완성';

  @override
  String get memoSuggestLearnDesc => '분류마다 자주 쓰는 메모를 간편 입력 메모 칸 아래에 보여 줘요';

  @override
  String memoSuggestFactExpense(String category, String memos) {
    return '자주 쓰는 $category: $memos';
  }

  @override
  String memoSuggestFactIncome(String category, String memos) {
    return '자주 쓰는 $category 메모: $memos';
  }

  @override
  String get budgetSectionTitle => '이번 달 예산';

  @override
  String get budgetSetCta => '예산 설정하기';

  @override
  String get budgetOverLabel => '예산 초과';

  @override
  String get budgetEditTitle => '예산 설정';

  @override
  String get budgetOverallLabel => '전체 월 예산';

  @override
  String get budgetCategorySection => '카테고리별 예산';

  @override
  String get budgetAddCategory => '카테고리 예산 추가';

  @override
  String budgetRemaining(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return '$nString원 남음';
  }

  @override
  String widgetTasksLeft(int n) {
    return '오늘 할 일 $n개 남음';
  }

  @override
  String get widgetAllDone => '오늘 몫 끝!';

  @override
  String get widgetMoneyLabel => '이번 달 지출';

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

    return '$spentString원 / 예산 $budgetString원';
  }

  @override
  String get widgetQuickMore => '더보기';

  @override
  String widgetQuickDesc(String category) {
    return '$category 지출 기록';
  }

  @override
  String get monthlyTrendSection => '월별 추이';

  @override
  String get searchTitle => '검색';

  @override
  String get searchHint => '일정·지출·목표 검색';

  @override
  String get searchEmptySub => '일정·지출·수입·목표·할 일을 단어 일부로 찾아보세요.';

  @override
  String get kindEvent => '일정';

  @override
  String get kindExpense => '지출';

  @override
  String get kindIncome => '수입';

  @override
  String get kindGoal => '목표';

  @override
  String get kindTask => '할 일';

  @override
  String get kindAlarm => '알람';

  @override
  String get quickKindBarLabel => '간편 입력 종류 고르기';

  @override
  String get searchFilterAll => '전체';

  @override
  String searchCount(String label, String count) {
    return '$label $count';
  }

  @override
  String searchDateTime(String date, String time) {
    return '$date $time';
  }

  @override
  String get searchClear => '검색어 지우기';

  @override
  String get searchNoResultTitle => '찾은 기록이 없어요';

  @override
  String get searchNoResultSub => '단어 일부만 넣거나 다른 말로 찾아보세요.';

  @override
  String get searchRecentTitle => '최근 검색';

  @override
  String get searchRecentClearAll => '모두 지우기';

  @override
  String searchRecentRemove(String query) {
    return '\'$query\' 지우기';
  }

  @override
  String get searchItemGone => '이 기록을 찾지 못했어요. 이미 지웠을 수 있어요.';

  @override
  String get rewardsTitle => '보상';

  @override
  String xpStat(int a, int b) {
    return '태스크 $a개 · 목표 $b개 달성';
  }

  @override
  String get badgesSection => '배지';

  @override
  String get badgeUnlocked => '획득';

  @override
  String get badgeLocked => '미획득';

  @override
  String get badgeFirstTask => '첫 태스크 완료';

  @override
  String get badgeTenTasks => '태스크 10개 완료';

  @override
  String get badgeFirstGoal => '첫 목표 달성';

  @override
  String get nudgeTitle => '알림';

  @override
  String get markAllRead => '모두 읽음';

  @override
  String get nudgeEmptyTitle => '받은 알림이 없어요';

  @override
  String get nudgeEmptySub => '목표를 며칠 미뤄 두면 코치가 살짝 알려 줘요.';

  @override
  String get moodTrendTitle => '무드 추이';

  @override
  String get moodEmptyTitle => '아직 기분 기록이 부족해요';

  @override
  String get moodNeedMore => '기분을 2번 이상 기록하면 추이를 보여 드려요.';

  @override
  String get archiveTitle => '완료·포기한 목표';

  @override
  String get archiveEmptyTitle => '아카이브가 비어 있어요';

  @override
  String get archiveEmptySub => '완료하거나 포기한 목표가 여기 모여요.';

  @override
  String get statusNotStarted => '시작 전';

  @override
  String get statusActive => '진행 중';

  @override
  String get statusCompleted => '완료';

  @override
  String get statusAbandoned => '포기';

  @override
  String get savingAllocTitle => '저축 배분 설정';

  @override
  String get stratWaterfall => '우선순위(워터폴)';

  @override
  String get stratRatio => '비율';

  @override
  String get stratEven => '균등';

  @override
  String get stratManual => '수동';

  @override
  String get allocNoGoals => '최상위 저축 목표가 없어요.';

  @override
  String get allocEvenDesc => '수입을 진행 중인 저축 목표에 똑같이 나눠요.';

  @override
  String get allocManualDesc => '자동으로 나누지 않고, 목표 상세에서 직접 입금해요.';

  @override
  String get weightLabel => '가중치';

  @override
  String get addGoalTitle => '목표 추가';

  @override
  String get typePrefix => '유형: ';

  @override
  String get deadlineBtn => '마감일';

  @override
  String get enterGoalTitle => '목표 제목을 입력해 주세요.';

  @override
  String get enterTargetAmount => '저축 목표는 목표 금액을 입력해 주세요.';

  @override
  String overdueBannerN(int n) {
    return '밀린 태스크 $n개';
  }

  @override
  String get doneMsg => '처리했어요!';

  @override
  String get failMsg => '처리에 실패했어요.';

  @override
  String get errorMsg => '오류가 발생했어요. 다시 시도해 주세요.';

  @override
  String ampmRegisteredAm(int hour) {
    return '$hour시를 오전으로 등록했어요';
  }

  @override
  String ampmRegisteredPm(int hour) {
    return '$hour시를 오후로 등록했어요';
  }

  @override
  String get ampmToAm => '오전으로';

  @override
  String get ampmToPm => '오후로';

  @override
  String get fixHint => '방금 저장한 것 고치기';

  @override
  String get fixToToday => '오늘로';

  @override
  String get fixToYesterday => '어제로';

  @override
  String get fixToTomorrow => '내일로';

  @override
  String get fixMovedToday => '오늘로 옮겼어요';

  @override
  String get fixMovedYesterday => '어제로 옮겼어요';

  @override
  String get fixMovedTomorrow => '내일로 옮겼어요';

  @override
  String get fixClearEnd => '끝 시각 빼기';

  @override
  String get fixEndCleared => '끝 시각을 뺐어요';

  @override
  String fixCategory(String category) {
    return '분류: $category';
  }

  @override
  String fixCategoryChanged(String category, String particle) {
    return '분류를 $category$particle 바꿨어요';
  }

  @override
  String ampmChanged(String time, String particle) {
    return '$time$particle 바꿨어요';
  }

  @override
  String get learnAmpmTitle => '오전·오후 고르기';

  @override
  String get learnAmpmDesc =>
      '결과 알림에서 오전·오후를 고친 시각은 다음부터 고친 쪽으로 넣어요. 문장에 오전·오후를 말하면 그대로 따라요';

  @override
  String learnAmpmFact(int hour, String when) {
    return '$hour시는 $when 봐요';
  }

  @override
  String get learnAmpmDawn => '새벽으로';

  @override
  String get learnAmpmMorning => '아침으로';

  @override
  String get learnAmpmForenoon => '오전으로';

  @override
  String get learnAmpmNoon => '낮으로';

  @override
  String get learnAmpmAfternoon => '오후로';

  @override
  String get learnAmpmEvening => '저녁으로';

  @override
  String get learnAmpmNight => '밤으로';

  @override
  String get offlineDone => '오프라인으로 처리했어요.';

  @override
  String resEditedEvent(String title, String when) {
    return '$title 일정을 바꿨어요 · $when';
  }

  @override
  String resEditedExpense(String label, String when, String amount) {
    return '$label 지출을 바꿨어요 · $when $amount';
  }

  @override
  String resEditedIncome(String label, String amount) {
    return '$label 수입을 바꿨어요 · $amount';
  }

  @override
  String resEditedAlarm(String when) {
    return '알람을 바꿨어요 · $when';
  }

  @override
  String resEditedAlarmLabeled(String label, String when) {
    return '\'$label\' 알람을 바꿨어요 · $when';
  }

  @override
  String resDeletedEvent(String when, String title) {
    return '$when $title 일정을 지웠어요';
  }

  @override
  String resDeletedExpense(String when, String label, String amount) {
    return '$when $label $amount 지출을 지웠어요';
  }

  @override
  String resDeletedIncome(String label, String amount) {
    return '$label $amount 수입을 지웠어요';
  }

  @override
  String resDeletedAlarm(String when) {
    return '$when 알람을 껐어요';
  }

  @override
  String resDeletedAlarmLabeled(String when, String label) {
    return '$when \'$label\' 알람을 껐어요';
  }

  @override
  String resEditedShort(String title) {
    return '$title 바꿈';
  }

  @override
  String resDeletedShort(String title) {
    return '$title 지움';
  }

  @override
  String resUndoneShort(String title) {
    return '$title 되돌림';
  }

  @override
  String get editKindEvent => '일정';

  @override
  String get editKindExpense => '지출';

  @override
  String get editKindIncome => '수입';

  @override
  String get editKindAlarm => '알람';

  @override
  String editNotFound(String hint, String kind) {
    return '\'$hint\'에 맞는 $kind을 찾지 못해 아무것도 바꾸지 않았어요';
  }

  @override
  String editNotFoundNoHint(String kind) {
    return '바꿀 $kind을 찾지 못해 아무것도 바꾸지 않았어요';
  }

  @override
  String get editNotChosen => '고르지 않아 아무것도 바꾸지 않았어요';

  @override
  String get editNoChange => '무엇으로 바꿀지 알아듣지 못해 그대로 두었어요';

  @override
  String get editNothingToUndo => '되돌릴 방금 입력이 없어요';

  @override
  String editChooseTitle(String kind) {
    return '어느 $kind을 바꿀까요?';
  }

  @override
  String deleteChooseTitle(String kind) {
    return '어느 $kind을 지울까요?';
  }

  @override
  String get offlineFail =>
      '오프라인이라 이해하지 못했어요. 금액·시간을 넣어 다시 입력하거나, 각 탭의 + 버튼을 이용해 주세요.';

  @override
  String get offlineFallbackDone => '서버에 닿지 못해 기기에서 처리했어요.';

  @override
  String get gateFallbackDone => '서버 사용 한도를 넘어 기기에서 처리했어요.';

  @override
  String get spendLegendLess => '적게';

  @override
  String get spendLegendMore => '많이';

  @override
  String resCalendar(String when, String title) {
    return '$when $title 일정을 넣었어요';
  }

  @override
  String resCalendarUsualLength(String when, String title, String length) {
    return '$when $title 일정을 평소처럼 $length으로 넣었어요';
  }

  @override
  String resUsualLengthShort(String length) {
    return '평소처럼 $length';
  }

  @override
  String get evOpen => '근거 보기';

  @override
  String get evOpenHint => '저장한 값이 어디서 왔는지 보기';

  @override
  String get evTitle => '어떻게 이해했나요';

  @override
  String get evTagline => '언어 모델은 해석만 하고, 저장한 값은 앱이 하나하나 확인해요.';

  @override
  String get evOriginServer => '서버의 언어 모델이 읽고, 날짜·시각은 앱이 이 기기에서 다시 계산했어요';

  @override
  String get evOriginDeviceModel => '기기 안의 언어 모델이 읽고, 날짜·시각·금액은 앱이 계산했어요';

  @override
  String get evOriginDeviceRules => '언어 모델 없이 이 기기의 규칙으로 읽었어요';

  @override
  String evTypedAs(String typed) {
    return '입력한 문장 \"$typed\"을(를) 띄어쓰기·줄임말·오타를 펴서 이렇게 읽었어요';
  }

  @override
  String get evOriginPhoto => '사진에서 읽은 글자를 서버가 해석했어요';

  @override
  String get evSentence => '문장';

  @override
  String get evSentencePhoto => '사진에서 읽은 글자';

  @override
  String get evSaved => '저장한 것';

  @override
  String get evNothingSaved => '저장한 것이 없어요';

  @override
  String get evChanges => '문장에 맞춰 바로잡은 것';

  @override
  String get evNoChanges => '바로잡은 것 없이 문장 그대로 저장했어요.';

  @override
  String get evSpanDate => '날짜';

  @override
  String get evSpanTime => '시각';

  @override
  String get evSpanAmount => '금액';

  @override
  String get evSpanWhat => '무엇';

  @override
  String get evSpanRepeat => '반복';

  @override
  String get evSpanCue => '단서';

  @override
  String get evKindCalendar => '일정';

  @override
  String get evKindExpense => '지출';

  @override
  String get evKindIncome => '수입';

  @override
  String get evKindAlarm => '알람';

  @override
  String get evKindMood => '기분';

  @override
  String get evKindTask => '끝낸 할 일';

  @override
  String get evKindGoal => '목표';

  @override
  String get evFieldTitle => '이름';

  @override
  String get evFieldDate => '날짜';

  @override
  String get evFieldTime => '시각';

  @override
  String get evFieldEnd => '끝';

  @override
  String get evFieldAmount => '금액';

  @override
  String get evFieldCategory => '분류';

  @override
  String get evFieldRepeat => '반복';

  @override
  String get evFieldRecurDay => '매달 받는 날';

  @override
  String get evAllDay => '종일';

  @override
  String get evDefaultName => '기본 이름';

  @override
  String get evRepeatDaily => '매일';

  @override
  String get evRepeatWeekly => '매주';

  @override
  String get evRepeatMonthly => '매달';

  @override
  String evDayOfMonth(String day) {
    return '$day일';
  }

  @override
  String evSrcSentence(String phrase) {
    return '문장의 ‘$phrase’';
  }

  @override
  String evSrcComputed(String phrase, String value) {
    return '‘$phrase’ → $value';
  }

  @override
  String get evHowClock => '오늘 기준으로 계산';

  @override
  String get evHowMatches => '문장의 말과 같아요';

  @override
  String get evSrcAmpmGuess =>
      '오전/오후를 말하지 않아 더 흔한 쪽으로 골랐어요. 결과 알림의 버튼으로 바꿀 수 있어요.';

  @override
  String evSrcAmpmCue(String cue) {
    return '오전/오후는 ‘$cue’ 낱말로 골랐어요';
  }

  @override
  String get evSrcLearned => '오전/오후는 지난번에 고친 것을 배워 골랐어요';

  @override
  String evSrcCategoryCue(String cue) {
    return '‘$cue’ 낱말로 분류를 골랐어요';
  }

  @override
  String evSrcUsualLength(String length) {
    return '끝은 말하지 않아 평소 길이($length)로 채웠어요';
  }

  @override
  String get evSrcInherited => '날짜 말이 없어 앞 일정의 날짜를 따랐어요';

  @override
  String get evSrcPastSpend => '이미 쓴 돈이라 미래 날짜 대신 오늘로 기록했어요';

  @override
  String get evSrcToday => '날짜를 말하지 않아 오늘로 기록했어요';

  @override
  String get evSrcReceiptToday => '영수증은 찍힌 날짜 대신 오늘로 기록해요';

  @override
  String get evSrcAllDay => '시각을 말하지 않아 종일 일정이에요';

  @override
  String get evSrcRemoved => '문장에 시각이 없어서 비웠어요';

  @override
  String get evSrcDefaultName => '이름을 말하지 않아 기본 이름을 썼어요';

  @override
  String get evSrcRuleFilled => '문장대로 채웠어요';

  @override
  String get evSrcModel => '문장에 그대로 있지는 않아 앞뒤 말로 짐작했어요. 다르면 아래에 알려 주세요.';

  @override
  String evNoteInventedTime(String time) {
    return '문장에 없는 시각($time)이 붙어 있어서 지우고 종일 일정으로 저장했어요';
  }

  @override
  String get evNoteAmountlessExpense => '문장에 금액이 없어서 지출 대신 일정으로 저장했어요';

  @override
  String get evNoteAmountlessIncome => '문장에 금액이 없어서 수입 대신 일정으로 저장했어요';

  @override
  String get evNoteAmountlessDropped => '문장에 금액이 없어서 돈 기록은 저장하지 않았어요';

  @override
  String evNoteDate(String change) {
    return '날짜를 오늘 기준으로 다시 계산했어요: $change';
  }

  @override
  String evNoteYear(String change) {
    return '연도를 바로잡았어요: $change';
  }

  @override
  String evNotePastSpend(String change) {
    return '이미 쓴 돈이라 미래 날짜 대신 오늘로 기록했어요: $change';
  }

  @override
  String evNoteTime(String change) {
    return '시각을 문장대로 다시 읽었어요: $change';
  }

  @override
  String evNoteRelative(String change) {
    return '\'30분 뒤\' 같은 말을 지금 시각 기준으로 계산했어요: $change';
  }

  @override
  String evNoteRecurDay(String day) {
    return '반복일을 문장대로 채웠어요: 매달 $day일';
  }

  @override
  String evNoteAmount(String change) {
    return '금액을 문장대로 다시 계산했어요: $change';
  }

  @override
  String evNoteGhostAmount(String amount) {
    return '문장에 없는 금액($amount)의 기록을 지웠어요';
  }

  @override
  String get evNoteAlarmToCalendar => '알람을 말하지 않아서 알람 대신 일정으로 저장했어요';

  @override
  String get evNoteExpenseToIncome => '들어온 돈을 말한 문장이라 지출 대신 수입으로 저장했어요';

  @override
  String get evNoteCalendarDropped => '할 일을 부탁한 문장이 아니라서 일정은 저장하지 않았어요';

  @override
  String evNoteTitle(String change) {
    return '문장에 없는 이름을 문장의 말로 바꿨어요: $change';
  }

  @override
  String get evNoteZeroAmount => '금액이 0원이라 저장하지 않았어요';

  @override
  String get evNoValue => '없음';

  @override
  String lengthHours(int h) {
    return '$h시간';
  }

  @override
  String lengthMinutes(int m) {
    return '$m분';
  }

  @override
  String lengthHoursMinutes(int h, int m) {
    return '$h시간 $m분';
  }

  @override
  String get eventLengthLearnTitle => '일정 길이';

  @override
  String get eventLengthLearnDesc => '시작 시각만 말한 일정에 평소 걸리던 만큼 끝 시각을 넣어요.';

  @override
  String eventLengthFact(String title, String particle, String length) {
    return '$title$particle 보통 $length';
  }

  @override
  String get eventTitlesLearnTitle => '자주 쓰는 일정';

  @override
  String get eventTitlesLearnDesc => '자주 쓴 일정 제목을 간편 입력과 일정 폼에서 먼저 보여 줘요.';

  @override
  String eventTitlesFact(String titles) {
    return '자주 쓰는 일정: $titles';
  }

  @override
  String resExpense(String when, String label, String amount) {
    return '$when $label $amount 지출을 기록했어요';
  }

  @override
  String resIncome(String label, String amount) {
    return '$label $amount 수입을 기록했어요';
  }

  @override
  String resAlarm(String when) {
    return '$when 알람을 맞췄어요';
  }

  @override
  String resAlarmLabeled(String when, String label) {
    return '$when \'$label\' 알람을 맞췄어요';
  }

  @override
  String get resMood => '오늘 기분을 기록했어요';

  @override
  String resTask(String title) {
    return '\'$title\' 할 일을 완료로 표시했어요';
  }

  @override
  String resMany(int n, String list) {
    return '$n건을 저장했어요 · $list';
  }

  @override
  String resMore(int n) {
    return '외 $n건';
  }

  @override
  String resAlarmShort(String when) {
    return '$when 알람';
  }

  @override
  String get resMoodShort => '기분';

  @override
  String resTaskShort(String title) {
    return '$title 완료';
  }

  @override
  String resGoalShort(String title) {
    return '$title 목표';
  }

  @override
  String get resUndone => '방금 저장한 것을 되돌렸어요';

  @override
  String resUndoneWithSaving(String amount) {
    return '저축 목표에 넣은 $amount까지 되돌렸어요';
  }

  @override
  String gateLimitDaily(String time) {
    return '오늘 사용 한도를 넘었어요. $time에 다시 열려요.';
  }

  @override
  String gateLimitMonthly(String date) {
    return '이번 달 사용 한도를 넘었어요. $date에 다시 열려요.';
  }

  @override
  String get gateFeatureLocked => '현재 요금제에서는 쓸 수 없는 기능이에요. 설정 > 계정에서 확인해 주세요.';

  @override
  String get decomposeFailedGeneric => '목표 분해에 실패했어요. 잠시 후 다시 시도해 주세요.';

  @override
  String get setLanguage => '언어';

  @override
  String get langKorean => '한국어';

  @override
  String get langEnglish => 'English';

  @override
  String get langSystem => '시스템 설정';

  @override
  String get templateLoadedMsg => '템플릿을 불러왔어요. 원하는 태스크만 선택해 확정하세요.';

  @override
  String levelShort(int level) {
    return 'Lv.$level';
  }

  @override
  String xpAmount(int xp) {
    return '$xp XP';
  }

  @override
  String get calAllDay => '종일';

  @override
  String get ddayToday => 'D-Day';

  @override
  String ddayBefore(int days) {
    return 'D-$days';
  }

  @override
  String ddayAfter(int days) {
    return 'D+$days';
  }

  @override
  String get dueTomorrow => '내일';

  @override
  String get taskDoneXp => '완료! +10 XP';

  @override
  String get taskMarkDone => '완료';

  @override
  String get taskMarkUndone => '완료 취소';

  @override
  String get taskMoveToday => '오늘로 옮기기';

  @override
  String get taskMovedToday => '오늘로 옮겼어요.';

  @override
  String get taskMoveTomorrow => '내일로';

  @override
  String get taskMovedTomorrow => '내일로 옮겼어요.';

  @override
  String get taskMoveDayLater => '하루 뒤로';

  @override
  String get taskMovedDayLater => '하루 뒤로 옮겼어요.';

  @override
  String get taskScheduleEvent => '일정으로 잡기';

  @override
  String get taskDeleted => '할 일을 지웠어요.';

  @override
  String get goalDoneXp => '목표 달성! +100 XP 🎉';

  @override
  String get addIncomeBtn => '수입 등록';

  @override
  String get addExpenseBtn => '지출 등록';

  @override
  String get allListSection => '전체 내역';

  @override
  String get incomeListSection => '수입 내역';

  @override
  String get historyEmpty => '이번 달 내역이 없어요.';

  @override
  String get incomesEmpty => '이번 달 수입이 없어요.';

  @override
  String get tasksSection => '태스크';

  @override
  String get otherCategory => '기타';

  @override
  String moreTasksN(int n) {
    return '외 $n개 태스크';
  }

  @override
  String streakDaysChip(int n) {
    return '$n일 연속';
  }

  @override
  String streakWeekChip(int n) {
    return '이번 주 $n회';
  }

  @override
  String get setOfflineModel => '오프라인 AI 모델';

  @override
  String get setOfflineModelOff => '네트워크 없이도 기본 기능을 처리해요 (약 284MB)';

  @override
  String get setOfflineModelOn => '설치했어요 · 네트워크 없이도 입력을 처리해요';

  @override
  String get modelDownloadBtn => '다운로드';

  @override
  String get modelDownloadDone => '오프라인 모델을 설치했어요.';

  @override
  String get modelDownloadFail => '다운로드에 실패했어요. 네트워크를 확인해 주세요.';

  @override
  String get modelDeleted => '오프라인 모델을 지웠어요.';

  @override
  String get setLicenses => '오픈소스 라이선스';

  @override
  String get setLicensesSub => '사용된 패키지·폰트·AI 모델 고지';

  @override
  String get setImportPick => '파일 선택';

  @override
  String get setAppLock => '앱 잠금';

  @override
  String get setAppLockSub => '앱을 열 때 생체 인증이나 기기 잠금으로 확인해요';

  @override
  String get appLockReason => 'D-AI-LY 잠금을 해제하려면 본인 확인이 필요해요';

  @override
  String get appLockLockedMsg => '앱이 잠겨 있어요';

  @override
  String get appLockUnlockBtn => '잠금 해제';

  @override
  String get inputAlarmDefaultLabel => '알람';

  @override
  String get alarmsEmpty => '맞춰 둔 알람이 없어요';

  @override
  String get alarmsEmptySub => '\'7시에 깨워줘\'처럼 입력하거나 + 버튼으로 맞추면 여기에 보여요';

  @override
  String get alarmsAdd => '알람 맞추기';

  @override
  String get alarmTurnOff => '알람 끄기';

  @override
  String get alarmTurnedOff => '알람을 껐어요.';

  @override
  String get alarmRestored => '알람을 다시 맞췄어요';

  @override
  String get alarmUnavailable =>
      '이 기기에서는 알람을 맞출 수 없어요. 알림이 꺼져 있다면 기기 설정에서 D-AI-LY 알림을 켜 주세요.';

  @override
  String get photoScheduleTooltip => '사진으로 일정 추가';

  @override
  String get photoScheduleTitle => '시간표에서 찾은 수업';

  @override
  String get photoScheduleHint => '저장할 수업을 고르세요. 매주 같은 요일·시각에 반복돼요.';

  @override
  String photoScheduleSave(int count) {
    return '$count개 저장';
  }

  @override
  String photoScheduleSaved(int count) {
    return '일정 $count개를 저장했어요.';
  }

  @override
  String photoScheduleSavedSkipped(int count, int skipped) {
    return '일정 $count개를 저장했어요. 이미 있는 $skipped개는 건너뛰었어요.';
  }

  @override
  String get photoScheduleAllExisting => '고른 수업은 이미 캘린더에 있어요.';

  @override
  String get photoScheduleFailed => '사진을 읽지 못했어요.';

  @override
  String weekdayShort(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      '1': '월',
      '2': '화',
      '3': '수',
      '4': '목',
      '5': '금',
      '6': '토',
      'other': '일',
    });
    return '$_temp0';
  }

  @override
  String weekdayLong(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      '1': '월요일',
      '2': '화요일',
      '3': '수요일',
      '4': '목요일',
      '5': '금요일',
      '6': '토요일',
      'other': '일요일',
    });
    return '$_temp0';
  }

  @override
  String get photoScheduleTitleEvents => '사진에서 찾은 일정';

  @override
  String get photoScheduleHintEvents => '저장할 일정을 고르세요.';

  @override
  String photoScheduleUntimed(String names) {
    return '시간이 없는 수업은 저장하지 않아요: $names';
  }

  @override
  String get photoScheduleNotFound => '사진에서 일정을 찾지 못했어요.';

  @override
  String get diaryTooltip => '하루 한 줄 일기';

  @override
  String get diaryTitle => '하루 한 줄 일기';

  @override
  String get diaryHint => '예: 점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 9시 회의 준비 좀 힘들다';

  @override
  String get diaryAnalyze => '정리하기';

  @override
  String diarySave(int count) {
    return '$count개 기록';
  }

  @override
  String diarySaved(int count) {
    return '일기에서 $count개를 기록했어요.';
  }

  @override
  String get diaryFoundOnline => '일기에서 찾은 항목이에요. 기록할 것만 남기세요.';

  @override
  String get diaryFoundOffline => '오프라인이라 기기에서 찾았어요. 기록할 것만 남기세요.';

  @override
  String get diaryNothingFound => '기록할 만한 지출·할 일·일정·기분을 찾지 못했어요.';

  @override
  String get diaryFailed => '일기를 정리하지 못했어요.';

  @override
  String get diaryKindExpense => '지출';

  @override
  String get diaryKindIncome => '수입';

  @override
  String get diaryKindTask => '끝낸 할 일';

  @override
  String get diaryKindEvent => '일정';

  @override
  String get diaryKindMood => '오늘의 기분';

  @override
  String planContextBusy(String days) {
    return '일정이 많은 $days요일은 피했어요';
  }

  @override
  String planContextPreferred(String days) {
    return '평소 잘 끝내는 $days요일에 배치했어요';
  }

  @override
  String get planContextSmall => '최근 완료율이 낮아 작게 나눴어요';

  @override
  String get viewMonth => '월';

  @override
  String get viewWeek => '주';

  @override
  String get viewThreeDay => '3일';

  @override
  String get viewList => '목록';

  @override
  String get moneyViewList => '내역';

  @override
  String get moneyViewCalendar => '달력';

  @override
  String get moneyViewCategory => '카테고리';

  @override
  String get moneyViewWeekly => '주간';

  @override
  String get a11yPrevRange => '이전';

  @override
  String get a11yNextRange => '다음';

  @override
  String get agendaEmpty => '앞으로 30일 동안 일정이 없어요.';

  @override
  String get moneyDayEmpty => '이 날 지출이 없어요.';

  @override
  String weekNth(int n) {
    return '$n주차';
  }

  @override
  String weekCount(int count) {
    return '$count건';
  }

  @override
  String weekTopCategory(String category) {
    return '최다 $category';
  }

  @override
  String get reportReadyNotification => '지난 한 주 회고가 준비됐어요.';

  @override
  String reportSpent(String amount) {
    return '이번 주 지출은 $amount원이에요.';
  }

  @override
  String reportSpendUp(String amount) {
    return '지난주보다 $amount원 더 썼어요.';
  }

  @override
  String reportSpendDown(String amount) {
    return '지난주보다 $amount원 덜 썼어요.';
  }

  @override
  String reportTopCategory(String category) {
    return '\'$category\' 지출이 가장 많았어요.';
  }

  @override
  String reportTasks(int planned, int done) {
    return '할 일 $planned개 중 $done개를 끝냈어요.';
  }

  @override
  String reportBusyDay(String day) {
    return '$day요일에 일정이 가장 많았어요.';
  }

  @override
  String reportLowMoodDay(String day) {
    return '$day요일 기분이 가장 낮았어요.';
  }

  @override
  String reportSuggestBusyMood(String day) {
    return '다음 주 $day요일엔 일정을 하나 줄여 보세요.';
  }

  @override
  String get reportSuggestSmaller => '다음 주엔 할 일을 조금 더 작게 나눠 보세요.';

  @override
  String reportSuggestSpend(String category) {
    return '다음 주엔 \'$category\' 지출을 한 번만 줄여 볼까요?';
  }

  @override
  String get reportSuggestKeep => '이번 주 흐름을 다음 주에도 이어 가 보세요.';

  @override
  String get reportTitle => '주간 회고';

  @override
  String get reportTooltip => '주간 회고';

  @override
  String get reportEmptyTitle => '아직 회고가 없어요';

  @override
  String get reportEmpty => '기록이 쌓이면 일요일 저녁부터\n지난 한 주를 정리해 드려요.';

  @override
  String get reportThisWeekSoFar => '이번 주 지금까지 보기';

  @override
  String get reportInProgress => '진행 중';

  @override
  String get reportNextWeek => '다음 주 제안';

  @override
  String get reportFromTemplate => '기기에서 만든 기본 회고예요.';

  @override
  String get reportStatSpend => '지출';

  @override
  String get reportStatTasks => '완료';

  @override
  String get reportStatMood => '기분';

  @override
  String get reportStatEvents => '일정';

  @override
  String get reportNoData => '이 주에는 기록이 없어요.';

  @override
  String calReminderSoon(String time, int minutes) {
    return '$time에 시작해요 · $minutes분 전 알림';
  }

  @override
  String get calReminderAllDay => '내일 종일 일정이에요';

  @override
  String get notifTaskDone => '완료';

  @override
  String get notifTaskTomorrow => '내일로';

  @override
  String get notifRemindLater => '30분 뒤 다시';

  @override
  String get notifReply => '답하기';

  @override
  String get notifReplySend => '보내기';

  @override
  String get notifReplyHint => '한 줄이면 충분해요';

  @override
  String get notifOpenCalendar => '일정 보기';

  @override
  String get notifRecord => '기록하기';

  @override
  String get eveningPromptTitle => '하루 마무리';

  @override
  String get eveningPromptBody => '오늘 쓴 돈이나 한 일, 한 줄로 알려 주세요';

  @override
  String get morningBriefTitle => '좋은 아침이에요';

  @override
  String morningBriefEvents(int n) {
    return '오늘 일정 $n개';
  }

  @override
  String morningBriefTasks(int n) {
    return '할 일 $n개';
  }

  @override
  String morningBriefBudgetLeft(int p) {
    return '이번 달 예산 $p% 남음';
  }

  @override
  String get morningBriefBudgetOver => '이번 달 예산을 넘었어요';

  @override
  String get morningBriefEmpty => '오늘은 비어 있어요. 하나 적어 볼까요?';

  @override
  String get setPrivacy => '개인정보 처리방침';

  @override
  String get setPrivacySub => '기기에 남는 것, 서버로 가는 것과 보관 기간';

  @override
  String get setPrivacyKoreanOnly =>
      'This policy is available in Korean only for now.';

  @override
  String get setWipe => '기기 기록 모두 지우기';

  @override
  String get setWipeSub => '일정·지출·목표·기분·입력 기록과 기기 안 백업을 지워요';

  @override
  String get setWipeConfirmTitle => '기기 기록을 모두 지울까요?';

  @override
  String get setWipeConfirmBody =>
      '일정, 지출·수입·예산, 목표·태스크, 기분, 입력한 문장 기록, 최근 검색어, 주간 회고, 예약된 알림, 기기 안의 백업 파일이 지워져요.\n\n앱 설정과 오프라인 모델은 남아요. 서버 동기화 사본은 동기화를 끄거나 계정을 삭제하면 지워져요.\n\n남겨 두려면 먼저 \'데이터 내보내기\'로 파일을 기기 밖에 보관해 두세요.';

  @override
  String get setWipeContinue => '계속';

  @override
  String get setWipeFinalTitle => '되돌릴 수 없어요';

  @override
  String get setWipeFinalBody => '지운 기록은 기기 밖에 보관한 백업 파일로만 되살릴 수 있어요. 정말 지울까요?';

  @override
  String get setWipeAction => '모두 지우기';

  @override
  String get setWipeDone => '기기 기록을 모두 지웠어요';

  @override
  String get chatImportTooltip => '대화에서 기록 찾기';

  @override
  String get chatImportTitle => '대화에서 기록 찾기';

  @override
  String get chatImportHint =>
      '카톡·DM 대화를 붙여 넣거나 스크린샷을 고르세요. 합의된 약속과 내가 내거나 받은 돈만 찾아요. 스크린샷은 기기에서 읽고, 이름은 서버로 보내지 않아요.';

  @override
  String get chatPasteLabel => '대화 붙여 넣기';

  @override
  String get chatPickScreenshots => '스크린샷 고르기';

  @override
  String get chatFind => '찾기';

  @override
  String get chatWhoTitle => '어느 쪽이 나인가요?';

  @override
  String get chatWhoHint => '고른 이름은 이 기기에만 기억해요.';

  @override
  String get chatWhoNone => '나는 대화에 없어요';

  @override
  String get chatPreviewTitle => '대화에서 찾은 기록';

  @override
  String get chatPreviewHint => '합의된 약속과 내가 내거나 받은 돈만 골랐어요. 저장할 것을 고르세요.';

  @override
  String chatBaseDay(String day) {
    return '대화에 날짜가 없어 $day을 기준으로 계산했어요.';
  }

  @override
  String get chatBaseDayChange => '날짜 바꾸기';

  @override
  String chatSave(int count) {
    return '$count개 저장';
  }

  @override
  String chatSaved(int count) {
    return '대화에서 $count개를 기록했어요.';
  }

  @override
  String get chatNothing => '대화에서 기록할 약속이나 돈을 찾지 못했어요.';

  @override
  String get chatReadFailed => '대화를 읽지 못했어요. 다시 시도해 주세요.';

  @override
  String get chatEmpty => '대화를 찾지 못했어요. 메시지가 보이는 스크린샷이나 대화 글을 넣어 주세요.';

  @override
  String get chatSpeakerMe => '나';

  @override
  String get chatSpeakerOther => '상대';

  @override
  String chatNoteDateFromPhrase(String phrase, String day) {
    return '$day 대화 기준으로 \'$phrase\'의 날짜를 계산했어요';
  }

  @override
  String chatNoteDateIsMessageDay(String day) {
    return '날짜 말이 없어 대화한 날($day)로 두었어요';
  }

  @override
  String chatNoteDateFromModel(String phrase) {
    return '\'$phrase\'의 날짜는 규칙으로 계산하지 못해 모델이 계산한 날짜를 썼어요';
  }

  @override
  String chatNoteTimeRemoved(String time) {
    return '대화에 없는 시각 $time을 지우고 종일로 두었어요';
  }

  @override
  String chatNoteShare(String total, String count) {
    return '총 $total원을 $count명으로 나눈 몫이에요';
  }

  @override
  String chatDropped(int count) {
    return '대화에 적힌 금액이나 날짜와 맞지 않는 $count개는 뺐어요.';
  }

  @override
  String chatOfferClipboard(String text) {
    return '복사한 대화: \'$text\'';
  }

  @override
  String chatOfferShared(String text) {
    return '공유한 대화: \'$text\'';
  }

  @override
  String get chatOfferAction => '대화에서 찾기';

  @override
  String get shareImageChat => '대화 스크린샷으로 읽기';

  @override
  String get expenseSourceChat => '대화';

  @override
  String get chatCaptureRegion => '화면에서 잡기';

  @override
  String get chatPasteCapture => '복사한 캡처 붙여 넣기';

  @override
  String get chatOpenFile => '대화 파일 열기';

  @override
  String get chatCaptureHintMac => '⌘⇧⌃4로 대화 부분을 잡아 복사했다면 ⌘V로 바로 읽어요.';

  @override
  String get chatNoClipboardImage =>
      '클립보드에 캡처가 없어요. ⌘⇧⌃4로 대화 부분을 잡은 뒤 다시 눌러 주세요.';

  @override
  String get chatCapturePermission =>
      '화면을 찍지 못했어요. 시스템 설정 > 개인정보 보호 및 보안 > 화면 및 시스템 오디오 기록에서 D-AI-LY를 허용해 주세요.';

  @override
  String get chatFileUnreadable =>
      '이 파일은 읽을 수 없어요. 카카오톡 \'대화 내보내기\'로 만든 txt·csv 파일이나 스크린샷을 넣어 주세요.';

  @override
  String chatTrimmed(int count) {
    return '대화가 길어 앞의 $count개 메시지는 빼고 최근 대화만 읽었어요.';
  }

  @override
  String get chatAlreadySaved => '이미 있어요';

  @override
  String chatAlreadyHint(int count) {
    return '이미 저장된 $count개는 선택을 풀어 두었어요. 다시 넣으려면 골라 주세요.';
  }

  @override
  String get exhibitLog => '전시 기록';

  @override
  String get exhibitLogSub =>
      '켜 두면 입력한 문장과 저장·정정 결과를 이 기기에만 남겨요. 전시가 끝나면 내보내서 평가와 기기 모델 재학습에 써요';

  @override
  String exhibitLogCount(int inputs, int fixes) {
    return '입력 $inputs건 · 정정 $fixes건';
  }

  @override
  String get exhibitLogExport => '기록 내보내기';

  @override
  String get exhibitLogClear => '기록 지우기';

  @override
  String get exhibitLogClearTitle => '전시 기록을 모두 지울까요?';

  @override
  String get exhibitLogClearBody => '이 기기에 남은 입력·정정 기록이 지워져요. 남기려면 먼저 내보내 두세요.';

  @override
  String get exhibitLogCleared => '전시 기록을 지웠어요';

  @override
  String get exhibitLogBadge => '입력한 문장을 개선용으로 기록하고 있어요';

  @override
  String fixSetTime(String time) {
    return '$time로 정하기';
  }

  @override
  String fixTimeSet(String time) {
    return '$time로 정했어요';
  }

  @override
  String rewardNext(int level, String name) {
    return '다음 보상 · Lv.$level $name';
  }

  @override
  String get rewardAllOpen => '모든 보상을 열었어요';

  @override
  String rewardLevelUp(int level) {
    return '레벨 $level 달성!';
  }

  @override
  String rewardNewOpened(String names) {
    return '새로 열린 보상: $names';
  }

  @override
  String get rewardSeeAll => '보상 보기';

  @override
  String get rewardOk => '확인';

  @override
  String get rewardEquip => '달기';

  @override
  String get rewardEquipped => '달고 있음';

  @override
  String rewardEquippedToast(String name) {
    return '$name 스티커를 달았어요';
  }

  @override
  String get rewardApplyTheme => '테마 적용';

  @override
  String rewardThemeApplied(String name) {
    return '$name 테마를 적용했어요';
  }

  @override
  String get rewardInUse => '사용 중';

  @override
  String rewardLockedAt(int level) {
    return 'Lv.$level에 열려요';
  }

  @override
  String get rewardStickers => '스티커';

  @override
  String get rewardStickersSub => '고른 동물이 홈 레벨 카드에 함께 있어요.';

  @override
  String get rewardThemes => '테마 색';

  @override
  String get rewardThemesSub => '앱 전체 색이 바뀌어요. 설정 > 색 팔레트에서도 고를 수 있어요.';

  @override
  String get rewardLevelTable => '레벨표';

  @override
  String rewardLevelRow(int level, int xp) {
    return 'Lv.$level · $xp XP부터';
  }

  @override
  String get rewardHowToEarn => 'XP 얻는 법';

  @override
  String get rewardXpRules => '기록 1건 +5 · 할 일 완료 +10 · 목표 달성 +100';

  @override
  String rewardRecordsStat(int n) {
    return '기록 $n건';
  }

  @override
  String get stickerChick => '병아리';

  @override
  String get stickerDog => '강아지';

  @override
  String get stickerCat => '고양이';

  @override
  String get stickerRabbit => '토끼';

  @override
  String get stickerBear => '곰';

  @override
  String get stickerFox => '여우';

  @override
  String get stickerPanda => '판다';

  @override
  String get stickerTiger => '호랑이';

  @override
  String get paletteViolet => '보라';

  @override
  String get paletteSky => '하늘';

  @override
  String get paletteSunset => '노을';

  @override
  String get paletteCherry => '체리';

  @override
  String get paletteInk => '먹';

  @override
  String paletteLockedSub(int level) {
    return 'Lv.$level에 열려요 · 보상';
  }

  @override
  String get planPrefsTitle => '계획 조건';

  @override
  String get planPrefsNone => '요일·시간을 정하면 그에 맞춰 다시 나눠요';

  @override
  String get planPrefsEdit => '조건 정하기';

  @override
  String get planPrefsWeekdays => '할 수 있는 요일';

  @override
  String get planPrefsStart => '시작일';

  @override
  String get planPrefsStartToday => '오늘부터';

  @override
  String planPrefsStartFrom(String date) {
    return '$date부터';
  }

  @override
  String get planPrefsMinutes => '하루에 쓸 수 있는 시간';

  @override
  String get planPrefsTimeOfDay => '하기 좋은 시간대';

  @override
  String get planPrefsMorning => '아침';

  @override
  String get planPrefsAfternoon => '오후';

  @override
  String get planPrefsEvening => '저녁';

  @override
  String get planPrefsNight => '밤';

  @override
  String get planPrefsNote => '메모 (예: 주말엔 2시간 가능)';

  @override
  String get planPrefsApply => '이 조건으로 다시 나누기';

  @override
  String get planPrefsClear => '조건 지우기';

  @override
  String planPrefsDaily(String time) {
    return '하루 $time';
  }

  @override
  String planMinutes(int n) {
    return '$n분';
  }

  @override
  String planHours(int n) {
    return '$n시간';
  }

  @override
  String get menuButton => '메뉴';

  @override
  String get menuSectionCommon => '기록하고 돌아보기';

  @override
  String get menuDiaryDesc => '오늘 하루를 한 줄로 남기고 기분을 골라요';

  @override
  String get menuChatImportDesc => '카톡·DM 캡처나 복사한 대화에서 약속과 지출을 찾아요';

  @override
  String get menuReportDesc => '지난 한 주의 일정·지출·목표를 정리해 보여 줘요';

  @override
  String get menuSavingAllocDesc => '여러 저축 목표에 돈을 어떤 순서와 비율로 나눌지 정해요';

  @override
  String get menuArchiveDesc => '다 이뤘거나 그만둔 목표를 다시 봐요';

  @override
  String get menuTodayDesc => '달력을 오늘 날짜로 돌려요';

  @override
  String get photoButton => '사진으로 기록';

  @override
  String get photoReading => '사진을 읽고 있어요…';

  @override
  String get photoReadFailed => '사진을 읽지 못했어요. 다시 시도해 주세요.';

  @override
  String get photoNoText => '사진에서 글자를 찾지 못했어요.';

  @override
  String get photoTake => '사진 찍기';

  @override
  String get photoAlbum => '앨범에서 고르기';

  @override
  String get photoFile => '사진·대화 파일 고르기';

  @override
  String get photoPasteCapture => '복사한 캡처 붙여넣기';

  @override
  String gridFolded(int from, int to) {
    return '$from–$to시 · 일정 없음';
  }

  @override
  String gridFoldAgain(int from, int to) {
    return '$from–$to시 접기';
  }

  @override
  String get gridZoomIn => '시간 칸 넓게';

  @override
  String get gridZoomOut => '시간 칸 좁게';

  @override
  String get guideTitle => '사용 설명서';

  @override
  String get guideSkip => '건너뛰기';

  @override
  String get guideNext => '다음';

  @override
  String get guideStart => '시작하기';

  @override
  String get guideDone => '닫기';

  @override
  String get menuGuideDesc => '입력창·+·사진·탭을 어떻게 쓰는지 다시 봐요';

  @override
  String get guideP1Title => 'D-AI-LY 사용 설명서';

  @override
  String get guideP1I1 => '한 문장이면 기록 끝';

  @override
  String get guideP1I1Body => '일정·지출·수입·목표·알람을 말하듯 적으면 알아서 나눠 저장해요.';

  @override
  String get guideP1I2 => '시험판이에요';

  @override
  String get guideP1I2Body =>
      '기록은 이 브라우저에만 남아요. 다른 사람에게 보이지 않고, 브라우저 데이터를 지우면 함께 지워져요.';

  @override
  String get guideP1I3 => '써 보고 알려 주세요';

  @override
  String get guideP1I3Body => '불편했던 점이나 이상하게 저장된 기록을 링크를 보낸 사람에게 편하게 알려 주세요.';

  @override
  String get guideP2Title => '아래 입력창에 한 문장';

  @override
  String get guideP2I1 => '일정';

  @override
  String get guideP2I1Body => '\"내일 오후 3시 치과\", \"매주 화목 7시 수업\"';

  @override
  String get guideP2I2 => '돈';

  @override
  String get guideP2I2Body => '\"점심 김밥 4500원\", \"월급 250만원 들어옴\"';

  @override
  String get guideP2I3 => '목표·알람';

  @override
  String get guideP2I3Body => '\"한 달 동안 책 2권 읽기\", \"내일 7시에 깨워줘\"';

  @override
  String get guideP2I4 => '한 번에 여러 개';

  @override
  String get guideP2I4Body =>
      '\"저녁 7시 강남역 약속, 택시비 12000원\"처럼 써도 둘로 나눠요. 저장 뒤 뜨는 줄의 [되돌리기]·[고치기]로 바로 고칠 수 있어요.';

  @override
  String get guideP3Title => '누르기만으로 넣기';

  @override
  String get guideP3I1 => '+ 버튼';

  @override
  String get guideP3I1Body =>
      '입력창 왼쪽 +를 누르면 지출·수입·일정·알람·목표 중 하나를 고르고, 분류와 금액·시각을 눌러서 넣어요.';

  @override
  String get guideP3I2 => '지금 탭에 맞게';

  @override
  String get guideP3I2Body =>
      '가계부에서는 지출, 캘린더에서는 일정, 목표에서는 목표로 열려요. 위쪽 칩으로 종류를 바꿔요.';

  @override
  String get guideP3I3 => '말로 넣기';

  @override
  String get guideP3I3Body => '마이크를 누르고 말하면 글자로 받아 같은 길로 저장해요(브라우저가 지원할 때).';

  @override
  String get guideP4Title => '사진과 대화';

  @override
  String get guideP4I1 => '사진 버튼';

  @override
  String get guideP4I1Body =>
      '입력창의 카메라 버튼으로 영수증, 행사 포스터, 시간표, 카톡·DM 캡처를 고르면 무엇인지 알아서 읽어요.';

  @override
  String get guideP4I2 => '사진은 밖으로 안 나가요';

  @override
  String get guideP4I2Body =>
      '글자는 이 브라우저 안에서 읽고 사진은 서버로 보내지 않아요. 처음 한 번은 인식 엔진을 받느라 몇 초 더 걸려요.';

  @override
  String get guideP4I3 => '대화 붙여넣기';

  @override
  String get guideP4I3Body =>
      '카톡 대화를 복사해 입력창에 붙여 넣고 보내면, 합의한 약속과 나눠 낸 돈만 찾아 보여 줘요.';

  @override
  String get guideP5Title => '네 개의 탭';

  @override
  String get guideP5I1 => '홈';

  @override
  String get guideP5I1Body =>
      '오늘 일정과 할 일, 레벨과 보상이 있어요. 레벨이 오르면 스티커와 색 테마가 열려요.';

  @override
  String get guideP5I2 => '목표';

  @override
  String get guideP5I2Body =>
      '목표를 만들면 주 단위 할 일로 나눠 줘요. 요일과 하루에 쓸 시간을 정하면 거기에 맞춰요.';

  @override
  String get guideP5I3 => '캘린더';

  @override
  String get guideP5I3Body =>
      '월·주·3일·목록으로 봐요. 일정 없는 새벽·밤은 접히고, 두 손가락이나 돋보기 버튼으로 시간 칸을 넓혀요.';

  @override
  String get guideP5I4 => '가계부';

  @override
  String get guideP5I4Body => '내역·달력·카테고리·주간으로 봐요. 수입·지출 칸을 누르면 그것만 걸러요.';

  @override
  String get guideP6Title => '메뉴와 고치기';

  @override
  String get guideP6I1 => '메뉴';

  @override
  String get guideP6I1Body => '왼쪽 위 [메뉴]에 하루 한 줄 일기, 주간 회고, 이 사용 설명서가 있어요.';

  @override
  String get guideP6I2 => '고치기·지우기';

  @override
  String get guideP6I2Body =>
      '기록을 누르면 고치고, 옆으로 밀면 지워요. \"치과 4시로 바꿔\"처럼 문장으로 고쳐도 돼요.';

  @override
  String get guideP6I3 => '알림·검색·설정';

  @override
  String get guideP6I3Body => '오른쪽 위 아이콘이에요. 설정에서 테마와 언어를 바꿔요.';

  @override
  String coachStepOf(int n, int total) {
    return '$n / $total';
  }

  @override
  String get coachSkip => '건너뛰기';

  @override
  String get coachNext => '다음';

  @override
  String get coachPrev => '이전';

  @override
  String get coachDone => '알겠어요';

  @override
  String get coachReplay => '사용법 다시 보기';

  @override
  String get coachReplayDesc => '지금 화면의 입력창 기능을 하나씩 다시 짚어 봐요';

  @override
  String get introTitle => 'D-AI-LY에 오신 걸 환영해요';

  @override
  String get introLead => '말하듯 적은 한 문장을 일정·가계부·목표로 알아서 정리해 주는 앱이에요.';

  @override
  String get introFooter => '들어가면 입력창의 기능을 화면에서 하나씩 짚어 드릴게요.';

  @override
  String get coachInputTitle => '한 문장으로 기록해요';

  @override
  String get coachInputBody =>
      '일정·지출·수입·목표·알람을 말하듯 적고 보내면 알아서 나눠 저장해요. 한 문장에 여러 개를 써도 둘로 나눠요. 저장한 뒤 뜨는 줄의 [되돌리기]로 바로 취소할 수 있어요.';

  @override
  String get coachInputEx1 => '내일 오후 3시 치과';

  @override
  String get coachInputEx2 => '점심 김밥 4500원, 택시 12000원';

  @override
  String get coachPasteTitle => '다른 곳의 문장을 그대로 붙여 넣어도 돼요';

  @override
  String get coachPasteBody =>
      '직접 치지 않아도 돼요. 카톡 대화, 카드 결제 문자, 메모, 메일에서 내용을 복사해 입력창에 붙여 넣고 보내세요. 카톡 대화를 통째로 붙여 넣으면 정한 약속과 나눠 낼 돈만 골라 보여 줘요.';

  @override
  String get coachPlusTitle => '+ 빠른 입력';

  @override
  String get coachPlusBody =>
      '글 쓰기가 번거로울 땐 +를 눌러요. 분류를 고르고 금액·시각 버튼만 눌러서 넣어요. 지금 보는 탭에 맞춰 지출·일정·목표로 열리고, 위쪽 칩으로 종류를 바꿔요.';

  @override
  String get coachPhotoTitle => '사진으로 기록';

  @override
  String get coachPhotoBody =>
      '영수증, 시간표·행사 포스터, 카톡·DM 캡처를 고르면 무엇인지 알아보고 읽어요. 글자는 기기 안에서 읽고, 사진은 서버로 보내지 않아요. 처음 한 번은 몇 초 더 걸려요.';

  @override
  String get coachMicTitle => '말로 기록';

  @override
  String get coachMicBody =>
      '마이크를 누르고 말하면 받아 적고, 말이 끝나면 바로 보내요. 듣는 중에 다시 누르면 멈춰요. 음성 인식을 지원하는 브라우저(크롬 등)에서 돼요.';

  @override
  String get coachGoalsInputTitle => '목표도 한 문장으로';

  @override
  String get coachGoalsInputBody =>
      '목표를 적으면 먼저 시작일·마감일·하루에 쓸 시간·요일을 묻고, 그 조건에 맞춰 주 단위 할 일로 나눠 줘요. 나눈 할 일은 고르고 고친 뒤 [확정]을 누르면 목표가 생겨요.';

  @override
  String get coachGoalsInputEx1 => '3개월 안에 토익 900점';

  @override
  String get coachGoalsInputEx2 => '한 달 동안 책 2권 읽기';

  @override
  String get coachGoalsPlusTitle => '+로 목표 만들기';

  @override
  String get coachGoalsPlusBody =>
      '이 탭에서 +를 누르면 목표 만들기로 열려요. 시험·운동·저축 같은 종류를 고르고 기간과 빈도를 눌러 계획을 만들어요.';

  @override
  String get coachCalInputTitle => '일정은 날짜·시각과 함께';

  @override
  String get coachCalInputBody =>
      '날짜와 시각을 같이 적으면 캘린더에 넣어요. 매주 반복되는 일정도 한 문장이면 돼요.';

  @override
  String get coachCalInputEx1 => '금요일 저녁 7시 강남역 약속';

  @override
  String get coachCalInputEx2 => '매주 화목 7시 수업';

  @override
  String get coachCalPhotoTitle => '시간표·포스터 사진';

  @override
  String get coachCalPhotoBody =>
      '수업 시간표나 행사 포스터 사진을 고르면 일정을 읽어 미리 보여 줘요. 넣을 것만 골라 저장해요.';

  @override
  String get coachMoneyPlusTitle => '누르기만 하는 가계부';

  @override
  String get coachMoneyPlusBody =>
      '+를 눌러 지출을 기록할 수 있어요. 지출 분류(카테고리)를 고르고 버튼으로 금액을 맞추면 끝이에요.';

  @override
  String get coachMoneyPhotoTitle => '영수증 사진';

  @override
  String get coachMoneyPhotoBody =>
      '영수증 사진을 고르면 가게·금액·날짜를 읽어 지출로 기록해요. 카드 결제 문자는 복사해서 입력창에 붙여 넣으면 돼요.';

  @override
  String get coachHeroTitle => '오늘 요약과 기분';

  @override
  String get coachHeroBody =>
      '시간대 인사 아래에 오늘 일정과 진행 중인 목표 수가 보여요. 습관 목표를 며칠째 이어 가는지, 밀린 할 일이 있는지도 여기에 떠요. 오른쪽 점선 동그라미를 누르면 오늘 기분을 이모지로 남기고, [추이 보기]에서 기분 변화를 볼 수 있어요.';

  @override
  String get coachLevelTitle => '레벨과 경험치(XP)';

  @override
  String get coachLevelBody =>
      '일정·지출·수입을 하나 기록하면 5 XP, 할 일을 끝내면 10 XP, 목표를 이루면 100 XP가 쌓여요. 첫 레벨업은 기록 10개면 돼요. 레벨이 오르면 짝수 레벨엔 동물 스티커, 홀수 레벨엔 새 테마 색이 열려요. 카드를 누르면 보상을 보고 스티커를 달거나 테마를 바꿀 수 있어요.';

  @override
  String get coachCalViewTitle => '월·주·3일·목록으로 보기';

  @override
  String get coachCalViewBody =>
      '위 버튼으로 보는 방식을 바꿔요. 월은 한 달 달력에 날마다 일정 제목을, 주·3일은 시간표, 목록은 일정을 날짜순으로 보여 줘요. 일정은 업무·약속 같은 분류마다 색으로 보이고, 메뉴 > 일정 분류와 색에서 색을 바꿔요. 시간표에서는 일정 없는 새벽·밤이 접히고, 두 손가락이나 돋보기 버튼으로 시간 칸을 넓혀요.';

  @override
  String get coachMoneyViewTitle => '내역·달력·카테고리·주간으로 보기';

  @override
  String get coachMoneyViewBody =>
      '위 버튼으로 보는 방식을 바꿔요. 내역은 날짜별 기록, 달력은 날마다 쓴 돈과 들어온 돈, 카테고리는 어디에 얼마 썼는지(누르면 그 내역만), 주간은 주마다 쓴 돈과 가장 많이 쓴 곳을 보여 줘요.';

  @override
  String get coachMoneyFilterTitle => '수입·지출만 골라 보기';

  @override
  String get coachMoneyFilterBody =>
      '수입이나 지출 칸을 누르면 그것만 걸러 보여요. 한 번 더 누르면 다시 전체예요. 맨 위 화살표로 지난달 기록도 볼 수 있어요.';

  @override
  String planHoursMinutes(int h, int m) {
    return '$h시간 $m분';
  }

  @override
  String get planCondPeriod => '기간';

  @override
  String get planCondNoEnd => '마감 없음';

  @override
  String planCondEndOn(String date) {
    return '$date까지';
  }

  @override
  String planCondWeeks(int n) {
    return '$n주';
  }

  @override
  String get planCondUnset => '정하지 않음';

  @override
  String get planCondMinus30 => '−30분';

  @override
  String get planCondPlus30 => '+30분';

  @override
  String get planCondPlus1h => '+1시간';

  @override
  String get planCondReset => '초기화';

  @override
  String planCondLead(String title) {
    return '\'$title\' 할 일을 나누기 전에 기간과 쓸 수 있는 시간을 알려 주세요.';
  }

  @override
  String get planCondMake => '이 조건으로 할 일 나누기';

  @override
  String get planCondSkip => '조건 없이';

  @override
  String get evTeachTitle => '다르게 이해했다면 알려 주세요';

  @override
  String get evTeachBody =>
      '알려 준 내용은 기억해 두고 다음 입력부터 반영해요. 방금 기록에서 바로잡을 것이 있으면 함께 고쳐요.';

  @override
  String get evTeachHint => '예: 치과는 오전 10시였어 · 나는 평일 저녁 7시에 운동해';

  @override
  String get evTeachSend => '알려 주기';

  @override
  String get evTeachSaved => '기억했어요. 다음 입력부터 이렇게 이해할게요.';

  @override
  String evTeachMemory(int n) {
    return '기억하고 있는 것 $n개';
  }

  @override
  String get evTeachForget => '잊기';

  @override
  String get catAuto => '자동';

  @override
  String catAutoAs(String name) {
    return '자동 · $name';
  }

  @override
  String get catNone => '분류 없음';

  @override
  String get catEdit => '분류·색 고치기';

  @override
  String get catTitle => '일정 분류와 색';

  @override
  String get catLead =>
      '분류마다 색을 정하면 캘린더에 그 색으로 보여요. 분류를 고르지 않은 일정은 제목으로 짐작해요(회의→업무, 약속·모임→약속, 수업·시험→공부, 운동·병원→건강).';

  @override
  String get catPickColor => '색 고르기';

  @override
  String get catDelete => '분류 지우기';

  @override
  String get catNewHint => '새 분류 이름 (예: 동아리)';

  @override
  String get catAdd => '더하기';

  @override
  String get catFull => '분류는 10개까지예요';

  @override
  String get menuCatDesc => '일정을 업무·약속처럼 나누고 색을 골라 한눈에 구별해요';

  @override
  String calMoreEvents(int n) {
    return '+$n';
  }

  @override
  String get catWork => '업무';

  @override
  String get catSocial => '약속';

  @override
  String get catStudy => '공부';

  @override
  String get catHealth => '건강';

  @override
  String get catPersonal => '개인';

  @override
  String evSrcUserNote(String note) {
    return '알려 준 ‘$note’대로 정했어요';
  }

  @override
  String evNoteFromUser(String note, String time) {
    return '알려 준 ‘$note’대로 시각을 $time(으)로 정했어요';
  }

  @override
  String get calWeekCopyShort => '지난주 가져오기';

  @override
  String evSrcPartOfDay(String phrase) {
    return '‘$phrase’의 기본 시각이에요(새벽 6시, 아침 8시, 점심 12시, 저녁 6시, 밤 9시)';
  }

  @override
  String evNotePartOfDay(String word, String time) {
    return '시각 없이 ‘$word’이라고만 해서 기본 시각 $time(으)로 넣었어요';
  }

  @override
  String get fixAllDay => '종일로';

  @override
  String get fixAllDayDone => '종일 일정으로 바꿨어요';
}

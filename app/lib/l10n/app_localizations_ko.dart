// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get appTitle => 'D-AI-LY';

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
  String get onbTitle3 => '놓치면 살짝 넛지';

  @override
  String get onbBody3 => '이탈을 감지해 부드럽게 다시 시작하도록 도와요.';

  @override
  String get onbTitle4 => '내 데이터는 내 기기에';

  @override
  String get onbBody4 => '개인 정보는 기기 안에만 저장하고 PII는 마스킹해요.';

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
  String get setReplayOnboarding => '온보딩 다시 보기';

  @override
  String get setReplayOnboardingSub => '다음 실행 시 소개 화면을 표시합니다.';

  @override
  String get setReplayOnboardingDone => '다음 실행 시 온보딩이 표시됩니다.';

  @override
  String get setExport => '데이터 내보내기';

  @override
  String get setExportSub => '전체 데이터를 백업 파일로 저장';

  @override
  String setExportDone(String path) {
    return '백업 저장: $path';
  }

  @override
  String get setImport => '데이터 가져오기';

  @override
  String get setImportSub => '백업 파일로 복원(기존 데이터 대체)';

  @override
  String get setImportConfirmTitle => '데이터 가져오기';

  @override
  String get setImportConfirmBody => '현재 데이터를 백업 파일 내용으로 대체합니다. 계속할까요?';

  @override
  String get setImportDone => '복원 완료. 앱을 다시 시작해 주세요.';

  @override
  String get setImportMissing => '백업 파일이 없어요.';

  @override
  String get commonCancel => '취소';

  @override
  String get commonRestore => '복원';

  @override
  String get setBackend => '백엔드 주소';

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
  String get homeGoalsSection => '진행 중인 목표';

  @override
  String get homeEmpty => '아래 입력창에 자연어로 일정·가계부·목표를 입력해 보세요.';

  @override
  String get inputHint => '무엇이든 자연어로 입력해보세요';

  @override
  String get moodDialogTitle => '오늘 기분은 어때요?';

  @override
  String get moodTrend => '추이 보기';
}

// 팜플렛·발표용 기능 화면 캡처 — 한 문장 두 건 저장, 사진 → 일정, 하루 한 줄 일기,
// 주간 회고를 실제 글꼴로 PNG 로 남긴다. 눈으로 보는 용도라 UI_SHOTS 가 없으면 건너뛴다.
//
//   UI_SHOTS=1 UI_SHOTS_DIR=/절대/경로 \
//     flutter test test/tool/pamphlet_shots_test.dart --update-goldens
import 'dart:io';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/schedule_photo.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/schedule_preview_sheet.dart';
import 'package:daily_app/features/diary/widgets/diary_sheet.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/app_snack.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _env = Platform.environment;
final _on = (_env['UI_SHOTS'] ?? '').isNotEmpty;
final _dir = _env['UI_SHOTS_DIR'] ?? '';

String get _materialIcons {
  final root =
      _env['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
}

const _emojiFont = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
    );
  }
  await loader.load();
}

ThemeData _theme() => AppTheme.light().copyWith(
  textTheme: AppTheme.light().textTheme.apply(
    fontFamilyFallback: const ['NotoColorEmoji'],
  ),
);

Widget _app(Widget child, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _theme(),
    locale: const Locale('ko'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  ),
);

/// 일기 조각마다 그 조각에 맞는 호출만 돌려주는 가짜 서버.
class _DiaryApi extends ApiService {
  _DiaryApi(this.tomorrow);
  final String tomorrow;

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    final calls = <Map<String, dynamic>>[
      if (text.contains('김밥'))
        {
          'name': 'add_expense',
          'arguments': {'amount': 4000, 'category': '식비', 'description': '김밥'},
        },
      if (text.contains('헬스'))
        {
          'name': 'complete_task',
          'arguments': {'task_hint': '헬스'},
        },
      if (text.contains('회의'))
        {
          'name': 'add_calendar',
          'arguments': {'title': '회의', 'date': tomorrow, 'time': '09:00'},
        },
      if (text.contains('힘들'))
        {
          'name': 'record_mood',
          'arguments': {'level': 2, 'note': '회의 준비가 힘들다'},
        },
    ];
    return {'success': true, 'functions_called': calls};
  }
}

class _Online extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

class _Tasks extends TasksRepository {
  @override
  Future<Map<String, dynamic>?> findOpenTaskByHint(String hint) async =>
      hint == '헬스' ? {'id': 1, 'title': '헬스장 가기', 'goal_id': 1} : null;
}

void main() {
  final today = DateTime.now();
  final tomorrow = DateTime(today.year, today.month, today.day + 1);

  setUpAll(() async {
    if (!_on) return;
    await _loadFont('Pretendard', [
      for (final f in Directory('assets/fonts').listSync())
        if (f.path.endsWith('.otf') && f.path.contains('Pretendard-')) f.path,
    ]);
    await _loadFont('MaterialIcons', [_materialIcons]);
    if (File(_emojiFont).existsSync()) {
      await _loadFont('NotoColorEmoji', [_emojiFont]);
    }
    Directory(_dir).createSync(recursive: true);
    goldenFileComparator = LocalFileComparator(
      Uri.file('$_dir/pamphlet_shots_test.dart'),
    );
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  void size(WidgetTester tester, double w, double h) {
    tester.view.physicalSize = Size(w * 3, h * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    debugDisableShadows = false;
    try {
      await tester.pump();
      await expectLater(
        find.byType(ProviderScope),
        matchesGoldenFile('$name.png'),
      );
    } finally {
      debugDisableShadows = true;
    }
  }

  Widget opener(Future<void> Function(BuildContext) open) => Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => open(context),
          child: const Text('open'),
        ),
      ),
    ),
  );

  group('팜플렛 캡처', () {
    testWidgets('한 문장 두 건 저장', (tester) async {
      size(tester, 390, 760);
      final events = [
        {
          'id': 1,
          'title': '팀 회의',
          'date': ymd(today),
          'time': '10:00',
          'end_time': '11:00',
        },
        {
          'id': 2,
          'title': '치과 예약',
          'date': ymd(tomorrow),
          'time': '15:00',
          'end_time': '16:00',
        },
      ];
      await tester.pumpWidget(
        _app(const CalendarScreen(), [
          calendarEventsProvider.overrideWith((ref) async => events),
        ]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('${tomorrow.day}').first);
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(CalendarScreen)),
      )!;
      debugDisableShadows = false;
      showAppSnack(
        tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)),
        l.resMany(2, '내일 오후 3:00 치과 예약, 식비 9,000원'),
        actionLabel: '되돌리기',
        onAction: () {},
      );
      await tester.pumpAndSettle();
      await shot(tester, 'pm_multi_intent');
    });

    testWidgets('포스터 사진 → 일정', (tester) async {
      size(tester, 390, 760);
      final y = today.year;
      const items = [
        SchedulePreviewItem(
          title: '개막식 · 초청 강연',
          weekday: null,
          date: '12-02',
          start: '14:00',
        ),
        SchedulePreviewItem(
          title: '캡스톤 작품 전시',
          weekday: null,
          date: '12-03',
          start: '10:00',
        ),
        SchedulePreviewItem(
          title: '해커톤 결선 발표',
          weekday: null,
          date: '12-05',
          start: '13:30',
        ),
        SchedulePreviewItem(title: '기말고사 기간', weekday: null, date: '12-14'),
      ];
      final plan = SchedulePhotoPlan(
        source: SchedulePhotoSource.server,
        items: [
          for (final e in items)
            SchedulePreviewItem(
              title: e.title,
              weekday: null,
              date: '$y-${e.date}',
              start: e.start,
            ),
        ],
        calls: [
          for (final _ in items) {'name': 'add_calendar', 'arguments': {}},
        ],
      );
      await tester.pumpWidget(
        _app(opener((c) => SchedulePreviewSheet.show(c, plan)), const []),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await shot(tester, 'pm_photo_events');
    });

    testWidgets('하루 한 줄 일기', (tester) async {
      size(tester, 390, 760);
      await tester.pumpWidget(
        _app(opener((c) => DiarySheet.show(c)), [
          apiServiceProvider.overrideWithValue(_DiaryApi(ymd(tomorrow))),
          connectivityProvider.overrideWithValue(_Online()),
          tasksRepositoryProvider.overrideWithValue(_Tasks()),
          ampmPreferenceProvider.overrideWith((_) async => const {}),
        ]),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 오전 9시 회의 준비 좀 힘들다',
      );
      await tester.tap(find.text('정리하기'));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await shot(tester, 'pm_diary');
    });

    testWidgets('주간 회고', (tester) async {
      size(tester, 390, 760);
      final monday = mondayOf(today);
      final reports = [
        WeeklyReport(
          stats: WeeklyStats(
            weekStart: monday.subtract(const Duration(days: 7)),
            expenseTotal: 146500,
            expensePrev: 182400,
            topCategories: const [('식비', 62000)],
            tasksPlanned: 5,
            tasksDone: 3,
            eventsCount: 6,
            busiestWeekday: 3,
            moodAvg: 3.6,
            moodCount: 5,
          ),
          summary:
              '수요일과 목요일에 일정이 몰려서 할 일 다섯 개 중 두 개를 미뤘어요. 지출은 '
              '지난주보다 줄었고, 기분은 주말로 갈수록 나아졌어요.',
          suggestion: '다음 주에는 수요일 오후를 비워 두고, 미룬 일 하나를 월요일 아침에 먼저 끝내 보세요.',
          source: 'llm',
          createdAt: monday,
        ),
      ];
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => reports),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'pm_weekly');
    });
  }, skip: _on ? false : 'UI_SHOTS=1 UI_SHOTS_DIR=<절대 경로> 로 돌릴 때만');
}

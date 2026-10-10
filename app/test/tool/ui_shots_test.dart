// 화면 캡처 하네스 — 실제 글꼴(Pretendard·Material 아이콘)로 가계부·캘린더 탭을 PNG 로
// 남긴다. 골든 비교가 아니라 눈으로 보는 용도라 UI_SHOTS 가 없으면 건너뛴다.
//
//   UI_SHOTS=1 UI_SHOTS_DIR=/절대/경로 \
//     flutter test test/tool/ui_shots_test.dart --update-goldens
//
// 같은 파일을 이전 커밋 워크트리에 복사해 돌리면 전후 비교 이미지가 나온다 — 그래서 앱의
// 새 API(테마 확장 등)는 쓰지 않고 화면·프로바이더만 쓴다.
import 'dart:io';
import 'dart:math' as math;

import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _env = Platform.environment;
final _on = (_env['UI_SHOTS'] ?? '').isNotEmpty;
final _dir = _env['UI_SHOTS_DIR'] ?? '';
const _skip = 'UI_SHOTS=1 UI_SHOTS_DIR=<절대 경로> 로 돌릴 때만';

/// 아이콘 글꼴은 Flutter SDK 안에 있다(FLUTTER_ROOT, 없으면 flutter_tester 위치 bin/cache/artifacts/engine/<플랫폼>/ 에서 거슬러 올라간다).
String get _materialIcons {
  final root =
      _env['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
}

/// 굵기는 글꼴 파일(OS/2)에 들어 있어 같은 패밀리에 차례로 넣으면 된다.
Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
    );
  }
  await loader.load();
}

Widget _app(Widget child, List<Override> overrides, {bool dark = false}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.dark() : AppTheme.light(),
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

void main() {
  final today = DateTime.now();
  final month = ym(today);
  // 이번 달 n일(오늘을 넘지 않게) — 미래 날짜 내역은 만들지 않는다.
  String day(int n) =>
      ymd(DateTime(today.year, today.month, math.min(n, today.day)));
  String monthAgo(int k, int n) =>
      ymd(DateTime(today.year, today.month - k, n));

  Map<String, dynamic> exp(
    int id,
    String date,
    int amount,
    String category,
    String merchant,
  ) => {
    'id': id,
    'date': date,
    'amount': amount,
    'category': category,
    'merchant': merchant,
    'created_at': '$date 12:${(id % 60).toString().padLeft(2, '0')}:00',
  };

  final expenses = <String, List<Map<String, dynamic>>>{
    month: [
      exp(1, day(1), 120000, '주거', '아파트 관리비'),
      exp(2, day(2), 9000, '식비', '김밥천국'),
      exp(3, day(3), 4500, '카페', '스타벅스'),
      exp(4, day(3), 1450, '교통', '지하철'),
      exp(5, day(4), 59000, '쇼핑', '무신사'),
      exp(6, day(5), 32000, '식비', '배달의민족'),
      exp(7, day(6), 15000, '문화', 'CGV'),
      exp(8, day(7), 55000, '통신', '휴대폰 요금'),
      exp(9, day(8), 6200, '카페', '투썸플레이스'),
      exp(10, day(9), 18000, '식비', '이마트'),
      exp(11, day(10), 12300, '교통', '택시'),
      exp(12, day(10), 8000, '의료', '약국'),
    ],
    // 월별 추이·전월 대비 줄이 비지 않게 지난 두 달도 조금 둔다.
    ym(DateTime(today.year, today.month - 1)): [
      exp(21, monthAgo(1, 3), 120000, '주거', '아파트 관리비'),
      exp(22, monthAgo(1, 9), 48000, '식비', '배달의민족'),
      exp(23, monthAgo(1, 15), 89000, '쇼핑', '무신사'),
      exp(24, monthAgo(1, 22), 55000, '통신', '휴대폰 요금'),
    ],
    ym(DateTime(today.year, today.month - 2)): [
      exp(31, monthAgo(2, 3), 120000, '주거', '아파트 관리비'),
      exp(32, monthAgo(2, 18), 64000, '식비', '이마트'),
    ],
  };
  final incomes = <String, List<Map<String, dynamic>>>{
    month: [
      {
        'id': 1,
        'amount': 3000000,
        'category': '월급',
        'date': day(25),
        'created_at': '${day(25)} 08:00:00',
      },
      {
        'id': 2,
        'amount': 50000,
        'category': '용돈',
        'date': day(5),
        'created_at': '${day(5)} 18:00:00',
      },
    ],
    ym(DateTime(today.year, today.month - 1)): [
      {
        'id': 11,
        'amount': 3000000,
        'category': '월급',
        'date': monthAgo(1, 25),
        'created_at': '${monthAgo(1, 25)} 08:00:00',
      },
    ],
  };

  final ledgerOverrides = <Override>[
    expensesProvider.overrideWith((ref, m) async => expenses[m] ?? []),
    incomesProvider.overrideWith((ref, m) async => incomes[m] ?? []),
    budgetsProvider.overrideWith((ref) async => []),
  ];

  final tomorrow = ymd(today.add(const Duration(days: 1)));
  final events = <Map<String, dynamic>>[
    {
      'id': 1,
      'date': ymd(today),
      'time': '10:00',
      'end_time': '11:00',
      'title': '팀 회의',
    },
    {'id': 2, 'date': ymd(today), 'time': null, 'title': '엄마 생신'},
    {
      'id': 3,
      'date': ymd(today),
      'time': '19:00',
      'end_time': '21:00',
      'title': '저녁 약속',
    },
    {'id': 4, 'date': tomorrow, 'time': '14:30', 'title': '치과 예약'},
    {'id': 5, 'date': day(3), 'time': '09:00', 'title': '중간고사'},
    {'id': 6, 'date': day(7), 'time': '13:00', 'title': '스터디'},
  ];

  setUpAll(() async {
    if (!_on) return;
    // 번들된 굵기를 모두(앱 pubspec 과 같은 파일들) — 굵기가 늘면 저절로 따라온다.
    await _loadFont('Pretendard', [
      for (final f in Directory('assets/fonts').listSync())
        if (f.path.endsWith('.otf') && f.path.contains('Pretendard-')) f.path,
    ]);
    await _loadFont('MaterialIcons', [_materialIcons]);
    Directory(_dir).createSync(recursive: true);
    // 골든을 UI_SHOTS_DIR 에 쓴다(기준 경로는 그 폴더 안의 가상 파일).
    goldenFileComparator = LocalFileComparator(
      Uri.file('$_dir/ui_shots_test.dart'),
    );
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// 논리 크기 w×h, 기기 배율 2 — PNG 는 물리 픽셀(2배)로 나온다.
  void size(WidgetTester tester, double w, double h) {
    tester.view.physicalSize = Size(w * 2, h * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  /// 그림자를 실제처럼 그린다(테스트 기본값은 그림자 대신 테두리).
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

  ScrollableState mainScroll(WidgetTester tester) => tester.state(
    find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first,
  );

  /// 뷰 전환 버튼을 눌러 고른 뒤 맨 위로 돌아간다(이전 화면은 버튼이 아래에 있어 먼저
  /// 보이게 스크롤한다). 좁은 칸에서 라벨이 없으면 아이콘을 누른다.
  Future<void> pickView(
    WidgetTester tester,
    String label,
    IconData icon,
  ) async {
    var target = find.text(label);
    if (target.evaluate().isEmpty) target = find.byIcon(icon);
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
    await tester.tap(target.first);
    await tester.pumpAndSettle();
    mainScroll(tester).position.jumpTo(0);
    await tester.pumpAndSettle();
  }

  Future<void> ledger(WidgetTester tester, {bool dark = false}) async {
    await tester.pumpWidget(
      _app(const ExpensesScreen(), ledgerOverrides, dark: dark),
    );
    await tester.pumpAndSettle();
  }

  group('UI 캡처', () {
    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';

      testWidgets('가계부 첫 화면 $theme 390', (tester) async {
        size(tester, 390, 844);
        await ledger(tester, dark: dark);
        await shot(tester, 'ledger_top_${theme}_390');
      });

      testWidgets('가계부 달력 뷰 $theme 390', (tester) async {
        size(tester, 390, 844);
        await ledger(tester, dark: dark);
        await pickView(tester, '달력', Icons.calendar_month_outlined);
        await shot(tester, 'ledger_calendar_view_${theme}_390');
      });
    }

    testWidgets('가계부 달력 뷰 light 360', (tester) async {
      size(tester, 360, 780);
      await ledger(tester);
      await pickView(tester, '달력', Icons.calendar_month_outlined);
      await shot(tester, 'ledger_calendar_view_light_360');
    });

    testWidgets('가계부 스크롤 후 뷰 전환 고정 light 390', (tester) async {
      size(tester, 390, 844);
      await ledger(tester);
      mainScroll(tester).position.jumpTo(600);
      await tester.pumpAndSettle();
      await shot(tester, 'ledger_scrolled_pinned_light_390');
    });

    testWidgets('가계부 주간 뷰 light 390', (tester) async {
      size(tester, 390, 844);
      await ledger(tester);
      await pickView(tester, '주간', Icons.bar_chart_outlined);
      await shot(tester, 'ledger_weekly_light_390');
    });

    testWidgets('캘린더 탭 light 390', (tester) async {
      size(tester, 390, 844);
      await tester.pumpWidget(
        _app(const CalendarScreen(), [
          calendarEventsProvider.overrideWith((ref) async => events),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'calendar_tab_light_390');
    });
  }, skip: _on ? false : _skip);
}

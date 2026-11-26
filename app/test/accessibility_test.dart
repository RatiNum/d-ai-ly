// 접근성 회귀 테스트.
//
// 이 앱은 아이콘만 있는 버튼이 많다(월 이동·삭제·보내기). tooltip 이 없으면
// 스크린리더가 읽을 것이 없어 **버튼의 용도를 알 수 없다**. 아래 두 가지를 고정한다.
//   ① 인터랙티브 아이콘에 접근성 라벨이 붙어 있는가
//   ② 큰 글씨(시스템 텍스트 크기 200%)·좁은 화면에서 레이아웃이 넘치지 않는가
//   ③ 그림뿐인 버튼·체크가 이름·상태를 가진 제 노드로 읽히는가
//
// ②는 저시력 사용자가 실제로 쓰는 설정이다. 오버플로는 예외로 잡히므로
// pumpWidget 이후 takeException 으로 검출한다.
import 'package:daily_app/core/services/rewards_service.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:daily_app/features/expenses/widgets/expense_form.dart';
import 'package:daily_app/features/expenses/widgets/income_form.dart';
import 'package:daily_app/features/expenses/widgets/money_view_widgets.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/features/goals/widgets/goal_form.dart';
import 'package:daily_app/features/home/widgets/hero_card.dart';
import 'package:daily_app/features/home/widgets/overdue_banner.dart';
import 'package:daily_app/features/home/widgets/today_card.dart';
import 'package:daily_app/features/rewards/presentation/rewards_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/providers/rewards_provider.dart';
import 'package:daily_app/providers/settings_provider.dart';
import 'package:daily_app/providers/streak_provider.dart';
import 'package:daily_app/providers/today_provider.dart';
import 'package:daily_app/shared/round_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:daily_app/features/rewards/data/rewards_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(
  Widget child, {
  double textScale = 1.0,
  Size? size,
  double keyboard = 0,
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: overrides,
  child: MediaQuery(
    data: MediaQueryData(
      textScaler: TextScaler.linear(textScale),
      size: size ?? const Size(400, 800),
      viewInsets: EdgeInsets.only(bottom: keyboard),
    ),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ko'),
      // 달력은 실제로 스크롤 컨테이너 안에 놓인다 — 세로는 스크롤되므로
      // 여기서 잡으려는 것은 **가로 오버플로**다(좁은 화면·큰 글씨).
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ),
);

/// 화면 크기를 [size] 로 맞춘다(논리 픽셀 = 물리 픽셀).
void _setView(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// 폼 시트는 실제처럼 showModalBottomSheet 로 띄운다.
final _sheets = <String, Future<Object?> Function(BuildContext)>{
  '지출 추가': (c) => ExpenseFormSheet.show(c, '2026-10'),
  '지출 수정': (c) => ExpenseFormSheet.show(
    c,
    '2026-10',
    expense: {
      'id': 1,
      'amount': 12000,
      'category': '식비',
      'merchant': '김밥집',
      'date': '2026-10-01',
    },
  ),
  '수입 추가': (c) => IncomeFormSheet.show(c, '2026-10'),
  '일정 추가': (c) => EventFormSheet.show(c, initialDate: DateTime(2026, 10, 1)),
  '일정 수정': (c) => EventFormSheet.show(
    c,
    event: {
      'id': 1,
      'title': '팀 회의',
      'date': '2026-10-01',
      'time': '10:00',
      'repeat': 'weekly',
      'alarm_yn': 1,
    },
  ),
  '목표 추가': (c) => GoalFormSheet.show(c),
};

Future<void> _openSheet(
  WidgetTester tester,
  Future<Object?> Function(BuildContext) open, {
  double textScale = 1.0,
  required Size size,
  double keyboard = 0,
}) async {
  _setView(tester, size);
  await tester.pumpWidget(
    _wrap(
      Builder(
        builder: (context) =>
            TextButton(onPressed: () => open(context), child: const Text('열기')),
      ),
      textScale: textScale,
      size: size,
      keyboard: keyboard,
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 저장 버튼까지 굴려 닿을 수 있다(키보드·화면 밖에 갇히지 않는다).
Future<void> _expectSaveReachable(WidgetTester tester, String name) async {
  final save = find.text('저장');
  expect(save, findsOneWidget, reason: name);
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  expect(save.hitTestable(), findsOneWidget, reason: name);
}

/// 저축 목표(금액 + 하위 목표·입금 버튼 줄).
const _savingGoal = <String, dynamic>{
  'id': 7,
  'type': 'saving',
  'title': '여행 자금',
  'current_value': 1250000,
  'target_value': 3000000,
  'progress': 41,
};

final _goalOverrides = <Override>[
  tasksProvider.overrideWith((ref, id) async => <Map<String, dynamic>>[]),
  subGoalsProvider.overrideWith((ref, id) async => <Map<String, dynamic>>[]),
  goalProgressProvider.overrideWith(
    (ref, id) async =>
        GoalProgress(goalId: id, total: 0, done: 0, remaining: const []),
  ),
];

final _monthExpenses = <Map<String, dynamic>>[
  for (var d = 1; d <= 28; d += 3)
    {
      'id': d,
      'date': '2026-10-${d.toString().padLeft(2, '0')}',
      'amount': 123456 * d,
      'category': d.isEven ? '생활용품·잡화' : '식비',
    },
];

MonthCalendar _calendar() => MonthCalendar(
  month: DateTime(2026, 8, 1),
  selected: DateTime(2026, 8, 15),
  weekdayLabels: const ['일', '월', '화', '수', '목', '금', '토'],
  eventDates: const {},
  onSelect: (_) {},
  onPrev: () {},
  onNext: () {},
  onTitleTap: () {},
);

void main() {
  testWidgets('월 이동 버튼에 접근성 라벨이 있다', (tester) async {
    await tester.pumpWidget(_wrap(_calendar()));
    // Tooltip 의 message 가 그대로 스크린리더 라벨이 된다 — 이게 없으면
    // 아이콘만 있는 버튼은 용도를 알 수 없다.
    expect(find.byTooltip('이전 달'), findsOneWidget);
    expect(find.byTooltip('다음 달'), findsOneWidget);
  });

  testWidgets('월 제목은 버튼으로 알려지고, 장식 화살표는 읽히지 않는다', (tester) async {
    await tester.pumpWidget(_wrap(_calendar()));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == '연·월 선택' &&
            w.properties.button == true,
      ),
      findsOneWidget,
      reason: '탭 가능한 제목인데 버튼으로 알려지지 않으면 스크린리더가 지나친다',
    );
    expect(
      find.ancestor(
        of: find.byIcon(Icons.arrow_drop_down),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
      reason: '순수 장식 아이콘을 읽으면 소음이 된다',
    );
  });

  testWidgets('월 이동 버튼의 탭 영역이 48 이상이다', (tester) async {
    // 달력 헤더 버튼은 minimumSize 34 로 **시각적으로만** 작다. 탭 영역은
    // Material 기본 tapTargetSize(padded)가 48x48 을 보장한다 — 실측 확인함.
    // 이 테스트가 지키는 것은 누군가 tapTargetSize: shrinkWrap 을 넣어
    // 탭 영역까지 34 로 줄여 버리는 회귀다(그 경우 34 가 되어 실패한다).
    await tester.pumpWidget(_wrap(_calendar()));
    for (final icon in [Icons.chevron_left, Icons.chevron_right]) {
      final size = tester.getSize(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
      );
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('텍스트 200% 확대에서도 달력이 넘치지 않는다', (tester) async {
    await tester.pumpWidget(_wrap(_calendar(), textScale: 2.0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('좁은 화면에 큰 글자(320dp·200%)를 함께 써도 달력이 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(_calendar(), textScale: 2.0, size: const Size(320, 800)),
    );
    expect(tester.takeException(), isNull);
    // 제목은 줄어들 뿐 버튼은 그대로 눌린다.
    expect(find.byTooltip('이전 달'), findsOneWidget);
    expect(find.byTooltip('다음 달'), findsOneWidget);
  });

  testWidgets('좁은 화면(320dp)에서도 달력이 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(_calendar(), size: const Size(320, 640)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('폼 시트 — 넘치지 않고 저장 버튼에 닿는다', () {
    for (final MapEntry(key: name, value: open) in _sheets.entries) {
      testWidgets('$name: 320dp·글자 200%', (tester) async {
        await _openSheet(
          tester,
          open,
          textScale: 2.0,
          size: const Size(320, 640),
        );
        expect(tester.takeException(), isNull, reason: name);
        await _expectSaveReachable(tester, name);
      });

      testWidgets('$name: 360x640 에 키보드가 올라와도', (tester) async {
        await _openSheet(
          tester,
          open,
          size: const Size(360, 640),
          keyboard: 300,
        );
        expect(tester.takeException(), isNull, reason: name);
        await _expectSaveReachable(tester, name);
      });
    }
  });

  testWidgets('정기 지출의 반복일은 1~31 만 받는다', (tester) async {
    await _openSheet(tester, _sheets['지출 추가']!, size: const Size(400, 800));
    await tester.enterText(find.byType(TextField).first, '12000');
    await tester.tap(find.text('매월 정기 지출'));
    await tester.pumpAndSettle();
    final day = find.widgetWithText(TextField, '매월 반복일 (1~31)');
    for (final bad in ['0', '32', '']) {
      await tester.enterText(day, bad);
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      expect(
        find.text('1~31 사이의 날짜를 입력해 주세요.'),
        findsOneWidget,
        reason: "'$bad'",
      );
      expect(find.byType(ExpenseFormSheet), findsOneWidget, reason: '닫히지 않는다');
    }
    // 고치기 시작하면 오류가 사라진다. 숫자 말고는 들어가지 않는다(음수 불가).
    await tester.enterText(day, '-5');
    await tester.pump();
    expect(find.text('1~31 사이의 날짜를 입력해 주세요.'), findsNothing);
    expect(
      tester.widget<TextField>(day).controller!.text,
      '5',
      reason: '부호는 걸러진다',
    );
  });

  testWidgets('정기 수입의 반복일은 1~31 만 받는다', (tester) async {
    await _openSheet(tester, _sheets['수입 추가']!, size: const Size(400, 800));
    await tester.enterText(find.byType(TextField).first, '3000000');
    await tester.tap(find.text('매월 정기 수입'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, '매월 반복일 (1~31)'),
      '0',
    );
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('1~31 사이의 날짜를 입력해 주세요.'), findsOneWidget);
    expect(find.byType(IncomeFormSheet), findsOneWidget);
  });

  for (final (label, size, scale) in [
    ('320dp·글자 200%', const Size(320, 800), 2.0),
    ('320dp·글자 130%', const Size(320, 800), 1.3),
    ('360dp', const Size(360, 800), 1.0),
  ]) {
    testWidgets('가계부 주간 요약·카테고리 줄이 넘치지 않는다: $label', (tester) async {
      _setView(tester, size);
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              WeeklySummaryList(
                month: '2026-10',
                expenses: _monthExpenses,
                incomes: const [],
              ),
              CategoryBreakdown(
                expenses: _monthExpenses,
                colors: const {},
                selected: null,
                onSelect: (_) {},
              ),
            ],
          ),
          textScale: scale,
          size: size,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 금액은 잘리지 않고 보인다.
      expect(find.textContaining('원'), findsWidgets);
    });

    testWidgets('저축 목표 상세의 금액·버튼 줄이 넘치지 않는다: $label', (tester) async {
      _setView(tester, size);
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => GoalDetailSheet.show(context, _savingGoal),
              child: const Text('열기'),
            ),
          ),
          textScale: scale,
          size: size,
          overrides: _goalOverrides,
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 입금 버튼이 화면 안에서 눌린다.
      final deposit = find.widgetWithText(OutlinedButton, '입금');
      expect(deposit.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(deposit).right,
        lessThanOrEqualTo(size.width),
        reason: '화면 밖으로 밀리지 않는다',
      );
    });
  }

  group('홈 카드 낭독', () {
    final todayTasks = [
      for (var i = 1; i <= 2; i++)
        {'id': i, 'goal_id': 1, 'title': '단어 $i회독', 'goal_title': '토익 900'},
    ];
    final homeOverrides = <Override>[
      todayEventsProvider.overrideWith((ref) async => []),
      overdueTasksProvider.overrideWith((ref) async => []),
      activeGoalsProvider.overrideWith((ref) async => []),
      maxHabitStreakProvider.overrideWith((ref) async => 0),
      latestMoodProvider.overrideWith((ref) async => null),
      todayTasksProvider.overrideWith((ref) async => todayTasks),
      todayDoneCountProvider.overrideWith((ref) async => 1),
    ];

    testWidgets('히어로 카드의 기분 버튼은 이름 붙은 버튼이다', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(const HomeHeroCard(), overrides: homeOverrides),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('오늘 기분 기록')),
        isSemantics(label: '오늘 기분 기록', isButton: true, hasTapAction: true),
      );
      // 마우스로 가리키면 같은 이름이 툴팁으로 보인다(데스크톱).
      expect(find.byTooltip('오늘 기분 기록'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('오늘 할 일 — 행마다 체크박스 노드, 카드는 탭으로 완료되지 않는다', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(const TodayCard(), overrides: homeOverrides),
      );
      await tester.pumpAndSettle();
      for (final t in todayTasks) {
        final title = t['title'] as String;
        expect(
          tester.getSemantics(find.text(title)),
          isSemantics(
            hasCheckedState: true,
            isChecked: false,
            hasTapAction: true,
          ),
          reason: title,
        );
        expect(
          tester.getSemantics(find.text(title)).label,
          allOf(contains(title), contains('토익 900')),
          reason: '행 하나가 제목·목표를 함께 읽는다',
        );
      }
      // 카드 제목 노드에는 탭 동작이 없다 — 예전에는 카드를 두 번 탭하면 할 일이 완료됐다.
      expect(
        tester.getSemantics(find.text('오늘 할 일')),
        isSemantics(hasTapAction: false),
      );
      handle.dispose();
    });

    testWidgets('라운드 체크는 보이는 원은 그대로, 탭 영역은 48 이다', (tester) async {
      await tester.pumpWidget(
        _wrap(const TodayCard(), overrides: homeOverrides),
      );
      await tester.pumpAndSettle();
      for (final box in tester.widgetList(find.byType(RoundCheck))) {
        final check = find.byWidget(box);
        expect(tester.getSize(check), const Size(48, 48));
        final circle = find.descendant(
          of: check,
          matching: find.byType(AnimatedContainer),
        );
        expect(tester.getSize(circle), const Size(20, 20));
      }
    });
  });

  testWidgets(
    "지난 할 일 배너의 '오늘로' 버튼은 보이는 크기는 촘촘해도 탭 영역이 48 이다",
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const OverdueBanner(),
          overrides: [
            overdueTasksProvider.overrideWith(
              (ref) async => [
                {'id': 1, 'title': '단어 외우기', 'scheduled_date': '2026-10-01'},
              ],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, '오늘로');
      final size = tester.getSize(button);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      final visible = find.descendant(
        of: button,
        matching: find.byType(Material),
      );
      expect(tester.getSize(visible).height, 32, reason: '보이는 버튼은 그대로');
    },
    // 데스크톱은 테마 밀도가 compact, 탭 영역 기본이 shrinkWrap 이다.
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  group('보상 화면 잠김 표시 대비', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
    }

    for (final palette in ThemePalette.values) {
      for (final (name, theme) in [
        ('light', AppTheme.light(palette: palette)),
        ('dark', AppTheme.dark(palette: palette)),
      ]) {
        testWidgets('${palette.name} $name: 4.5:1 이상', (tester) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                rewardStatsProvider.overrideWith(
                  (ref) async => const RewardStats(),
                ),
                rewardStateProvider.overrideWith(
                  (ref) async => const RewardState(stats: RewardStats()),
                ),
              ],
              child: MaterialApp(
                theme: theme,
                locale: const Locale('ko'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const RewardsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final bg = theme.scaffoldBackgroundColor;
          // 배지는 스티커·테마 색·레벨표 아래에 있다 — 내려서 본다.
          await tester.drag(find.byType(ListView), const Offset(0, -4000));
          await tester.pumpAndSettle();
          final locked = find.text('미획득');
          expect(locked, findsWidgets);
          for (final t in tester.widgetList<Text>(locked)) {
            final r = contrast(t.style!.color!, bg);
            expect(r, greaterThanOrEqualTo(4.5), reason: '글자 $r');
          }
          for (final icon in tester.widgetList<Icon>(
            find.byIcon(Icons.lock_outline),
          )) {
            expect(icon.color, theme.colorScheme.onSurfaceVariant);
          }
        });
      }
    }
  });
}

// D-AI-LY가 배운 것 — 모든 학습이 한 목록에 모이고, 화면은 학습마다 배운 것(없으면 빈
// 문구)·켜기 스위치·처음부터 다시 배우기를 보여 준다. 끄고 켜면 그 학습을 쓰는 provider 를
// 다시 계산하게 한다. 설정 줄은 켜 둔 수를, 홈의 시간대 제안 카드는 '배운 것 보기'를 단다.
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/learning/learning_registry.dart';
import 'package:daily_app/features/learning/presentation/learned_screen.dart';
import 'package:daily_app/features/learning/widgets/learned_settings_tile.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/features/suggestions/suggestion_providers.dart';
import 'package:daily_app/features/suggestions/widgets/time_pattern_card.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source extends LearningSource {
  _Source(this.id, {this.learned = const [], bool enabled = true})
    : _enabled = enabled;

  @override
  final String id;
  final List<String> learned;
  bool _enabled;
  final toggles = <bool>[];
  var resets = 0;

  @override
  String title(AppLocalizations l) => '학습 $id';

  @override
  String description(AppLocalizations l) => '$id 설명';

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async => [
    for (final t in learned) LearnedFact(t),
  ];

  @override
  Future<bool> isEnabled() async => _enabled;

  @override
  Future<void> setEnabled(bool on) async {
    toggles.add(on);
    _enabled = on;
  }

  @override
  Future<void> reset() async => resets++;
}

/// 다시 계산된 횟수를 세는 provider — 학습을 쓰는 화면 대신.
var _builds = 0;
final _dependent = FutureProvider<int>((ref) async => ++_builds);

/// 화면에 보이는 글 — 줄바꿈용 보이지 않는 글자(어절 결합자 U+2060, 줄을 바꾸지 않는
/// 띄어쓰기 U+00A0)를 걷어 내고 비교한다.
Finder _text(String text) => find.byWidgetPredicate(
  (w) =>
      w is Text &&
      w.data?.replaceAll('\u2060', '').replaceAll('\u00A0', ' ') == text,
);

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('ko'),
    home: home,
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _builds = 0;
  });

  test('모든 학습이 입력 습관 → 가계부 → 일정 순서로 한 목록에 모인다', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final entries = container.read(learningEntriesProvider);
    expect(
      [for (final e in entries) e.source.id],
      [
        'input_suggestions',
        'favorites',
        'quick_order',
        'amount_steps',
        'memo_suggest',
        'time_patterns',
        'recurring_detect',
        'frequent_money',
        'routines',
        'event_duration',
        'event_titles',
        'ampm_preference',
        'recurring_events',
      ],
    );
    expect(
      container.read(learningSourcesProvider).map((s) => s.id).toSet(),
      hasLength(13),
      reason: 'id 가 겹치면 설정 키가 섞인다',
    );
    final sections = [for (final e in entries) e.section];
    expect(
      sections,
      orderedEquals([...sections]..sort((a, b) => a.index.compareTo(b.index))),
    );
  });

  group('배운 것 화면', () {
    late _Source pattern;
    late _Source empty;
    late _Source off;

    List<Override> overrides() => [
      learningEntriesProvider.overrideWithValue([
        LearningEntry(LearningSection.input, empty),
        LearningEntry(LearningSection.money, pattern, dependents: [_dependent]),
        LearningEntry(LearningSection.schedule, off),
      ]),
    ];

    /// 카드 셋이 한 화면에 다 들어오게.
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    setUp(() {
      pattern = _Source('time', learned: ['평일 12시 반쯤 식비 9,000원']);
      empty = _Source('empty');
      off = _Source('off', learned: ['회의는 보통 1시간'], enabled: false);
    });

    testWidgets('머리말, 묶음, 배운 것과 빈 문구, 꺼 둔 학습', (tester) async {
      tall(tester);
      await tester.pumpWidget(_app(const LearnedScreen(), overrides()));
      await tester.pumpAndSettle();

      expect(find.text('D-AI-LY가 배운 것'), findsOneWidget);
      expect(_text(('기기 안 기록으로만 배우고, 서버로 보내지 않아요.')), findsOneWidget);
      for (final s in ['입력 습관', '가계부', '일정']) {
        expect(find.text(s), findsOneWidget);
      }
      expect(_text(('평일 12시 반쯤 식비 9,000원')), findsOneWidget);
      expect(_text(('아직 배운 게 없어요. 쓰다 보면 여기에 쌓여요.')), findsOneWidget);
      // 꺼 둔 학습도 배운 것은 보이고, 스위치는 꺼져 있다.
      expect(_text(('회의는 보통 1시간')), findsOneWidget);
      final switches = tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .map((s) => s.value)
          .toList();
      expect(switches, [true, true, false]);
      expect(_text(('처음부터 다시 배우기')), findsNWidgets(3));
    });

    testWidgets('꺼 둔 학습이 보여 줄 것이 없으면 빈 문구 대신 꺼 뒀다고만 한다', (tester) async {
      await tester.pumpWidget(
        _app(const LearnedScreen(), [
          learningEntriesProvider.overrideWithValue([
            LearningEntry(LearningSection.money, _Source('x', enabled: false)),
          ]),
        ]),
      );
      await tester.pumpAndSettle();
      expect(_text('아직 배운 게 없어요. 쓰다 보면 여기에 쌓여요.'), findsNothing);
      expect(_text('꺼 뒀어요. 배운 것은 남아 있고, 다시 켜면 써요.'), findsOneWidget);
    });

    testWidgets('스위치는 학습을 끄고 켜며, 그 학습을 쓰는 provider 를 다시 계산하게 한다', (
      tester,
    ) async {
      tall(tester);
      await tester.pumpWidget(_app(const LearnedScreen(), overrides()));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LearnedScreen)),
      );
      expect(await container.read(_dependent.future), 1);
      expect(await container.read(learningEnabledCountProvider.future), 2);

      await tester.tap(_text(('학습 time')));
      await tester.pumpAndSettle();
      expect(pattern.toggles, [false]);
      expect(await pattern.isEnabled(), isFalse);
      expect(await container.read(_dependent.future), 2, reason: '다시 계산');
      expect(await container.read(learningEnabledCountProvider.future), 1);
      expect(_text(('꺼 뒀어요. 배운 것은 남아 있고, 다시 켜면 써요.')), findsNWidgets(2));

      await tester.tap(_text(('학습 time')));
      await tester.pumpAndSettle();
      expect(pattern.toggles, [false, true]);
      expect(await container.read(_dependent.future), 3);
      expect(empty.toggles, isEmpty, reason: '다른 학습은 그대로');
    });

    testWidgets('맥: 키보드로 스위치 줄에 가서 스페이스로 끈다', (tester) async {
      await tester.pumpWidget(_app(const LearnedScreen(), overrides()));
      await tester.pumpAndSettle();
      // 첫 학습 줄까지 Tab(앱바의 뒤로 가기 버튼은 없다).
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(empty.toggles, [false]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('처음부터 다시 배우기는 확인을 받은 뒤에만 초기화한다', (tester) async {
      await tester.pumpWidget(_app(const LearnedScreen(), overrides()));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LearnedScreen)),
      );
      expect(await container.read(_dependent.future), 1);
      final resetButton = _text(('처음부터 다시 배우기')).at(1);

      await tester.ensureVisible(resetButton);
      await tester.tap(resetButton);
      await tester.pumpAndSettle();
      expect(_text(('처음부터 다시 배울까요?')), findsOneWidget);
      expect(
        _text("지금까지 '학습 time'에서 배운 것을 잊고 지금부터 다시 배워요. 적어 둔 기록은 지우지 않아요."),
        findsOneWidget,
      );
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(pattern.resets, 0);

      await tester.tap(resetButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('다시 배우기'));
      await tester.pumpAndSettle();
      expect(pattern.resets, 1);
      expect(empty.resets + off.resets, 0);
      expect(await container.read(_dependent.future), 2, reason: '다시 계산');
      expect(_text(("'학습 time' 학습을 처음부터 다시 시작했어요")), findsOneWidget);
    });

    for (final (w, scale) in [(320.0, 2.0), (390.0, 1.0)]) {
      testWidgets('폭 $w · 글자 $scale배에서도 넘치지 않는다', (tester) async {
        tester.view.physicalSize = Size(w, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final long = _Source(
          'long',
          learned: [
            '평일 아침에는 카페, 점심·오후에는 식비, 저녁에는 배달을 첫 줄 앞에 둬요',
            '카페는 보통 4,500원, 금액 버튼은 +100 · +500 · +1천 · +5천',
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              learningEntriesProvider.overrideWithValue([
                LearningEntry(LearningSection.input, long),
                LearningEntry(LearningSection.money, empty),
              ]),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('ko'),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const LearnedScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('설정 줄은 켜 둔 학습 수를 보여 주고 배운 것 화면을 연다', (tester) async {
    final entries = [
      LearningEntry(LearningSection.input, _Source('a')),
      LearningEntry(LearningSection.input, _Source('b', enabled: false)),
      LearningEntry(LearningSection.money, _Source('c')),
    ];
    await tester.pumpWidget(
      _app(const Scaffold(body: LearnedSettingsTile()), [
        learningEntriesProvider.overrideWithValue(entries),
      ]),
    );
    await tester.pumpAndSettle();
    expect(_text(('2가지를 배우는 중')), findsOneWidget);

    await tester.tap(find.text('D-AI-LY가 배운 것'));
    await tester.pumpAndSettle();
    expect(find.byType(LearnedScreen), findsOneWidget);

    // 화면에서 끄고 돌아오면 수가 줄어 있다.
    await tester.tap(_text(('학습 a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_text(('1가지를 배우는 중')), findsOneWidget);
  });

  testWidgets('홈의 시간대 제안 카드에서 배운 것 화면으로 간다', (tester) async {
    const lunch = TimePattern(
      category: '식비',
      merchant: '김밥천국',
      amount: 9000,
      dayKind: DayKind.weekday,
      minute: 12 * 60 + 30,
      days: 4,
      count: 4,
    );
    await tester.pumpWidget(
      _app(const Scaffold(body: TimePatternCard()), [
        timePatternSuggestionsProvider.overrideWith((ref) async => [lunch]),
        learningEntriesProvider.overrideWithValue([
          LearningEntry(LearningSection.money, _Source('time')),
        ]),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('배운 것 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(LearnedScreen), findsOneWidget);
    expect(_text(('학습 time')), findsOneWidget);
  });
}

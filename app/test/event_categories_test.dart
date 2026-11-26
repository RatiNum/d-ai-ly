// 일정 분류와 색(11-26) — 회사 일정과 사적인 약속을 다른 색으로. 고르지 않은 일정은 제목으로
// 짐작하고, 사용자가 일정마다 고르거나 분류 이름·색을 고친다. 달력 칸에는 그날 일정 제목이
// 분류 색 띠로 두 줄까지 보인다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/data/event_categories.dart';
import 'package:daily_app/features/calendar/widgets/event_categories_sheet.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];
  final categories = <int, String?>{};
  final updated = <int>[];

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    inserted.add({'title': title});
    return inserted.length;
  }

  @override
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async => updated.add(id);

  @override
  Future<void> setEndTime(int id, String? endTime) async {}

  @override
  Future<void> setCategory(int id, String? category) async =>
      categories[id] = category;
}

class _Titles extends EventTitlesLearning {
  const _Titles();
  @override
  Future<List<String>> frequent() async => const [];
}

class _Lengths extends EventDurationLearning {
  const _Lengths();
  @override
  Future<bool> isEnabled() async => false;
  @override
  Future<EventLengths> learned() async => const EventLengths();
}

final _cats = defaultEventCategories();

Widget _app(Widget home, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        home: home,
      ),
    );

void main() {
  setUpAll(() => initializeDateFormatting('ko'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('분류 짐작', () {
    test('제목의 말로 기본 분류를 짐작한다', () {
      String? key(String title) => inferEventCategory(title, _cats)?.key;
      expect(key('팀 회의'), 'work');
      expect(key('거래처 미팅'), 'work');
      expect(key('강남역 친구 약속'), 'social');
      expect(key('치과'), 'health');
      expect(key('헬스'), 'health');
      expect(key('토익 수업'), 'study');
      expect(key('엄마 생신 선물 사기'), isNull);
      // 앞 분류가 이긴다.
      expect(key('회의 끝나고 약속'), 'work');
    });

    test('고른 분류가 짐작보다 먼저, none 이면 분류 없음, 지운 분류는 짐작하지 않는다', () {
      expect(categoryOf({'title': '팀 회의'}, _cats)?.key, 'work');
      expect(
        categoryOf({'title': '팀 회의', 'category': 'social'}, _cats)?.key,
        'social',
      );
      expect(categoryOf({'title': '팀 회의', 'category': 'none'}, _cats), isNull);
      final noWork = _cats.where((c) => c.key != 'work').toList();
      expect(categoryOf({'title': '팀 회의'}, noWork), isNull);
    });

    test('분류 목록은 고치고 더하고 지운 것을 기기에 남긴다', () async {
      final first = ProviderContainer();
      addTearDown(first.dispose);
      final ctrl = first.read(eventCategoriesProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      await ctrl.update(_cats.first.copyWith(name: '회사'));
      final added = await ctrl.add('동아리');
      expect(added, isNotNull);
      final now = first.read(eventCategoriesProvider);
      expect(
        now.map((c) => c.color).toSet().length,
        now.length,
        reason: '새 분류는 쓰지 않은 색부터',
      );
      await ctrl.remove('study');

      final again = ProviderContainer();
      addTearDown(again.dispose);
      again.read(eventCategoriesProvider);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final loaded = again.read(eventCategoriesProvider);
      final names = loaded.map((c) => c.name).toList();
      expect(names.first, '회사');
      expect(names, contains('동아리'));
      expect(loaded.map((c) => c.key), isNot(contains('study')));
    });
  });

  group('일정 폼의 분류 칩', () {
    late _Calendar cal;

    Future<void> open(
      WidgetTester tester, {
      Map<String, dynamic>? event,
    }) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      cal = _Calendar();
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => EventFormSheet.show(context, event: event),
                child: const Text('열기'),
              ),
            ),
          ),
          overrides: [
            calendarRepositoryProvider.overrideWithValue(cal),
            eventTitlesLearningProvider.overrideWithValue(const _Titles()),
            eventDurationLearningProvider.overrideWithValue(const _Lengths()),
          ],
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('제목을 치면 자동 칩이 짐작한 분류를 보이고, 고른 분류로 저장한다', (tester) async {
      await open(tester);
      expect(find.text('자동'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '팀 회의');
      await tester.pump();
      expect(find.text('자동 · 업무'), findsOneWidget);
      // 자동 그대로 저장하면 분류 칸은 비워 둔다(제목으로 짐작).
      await tester.ensureVisible(find.byKey(const Key('cat-social')));
      await tester.tap(find.byKey(const Key('cat-social')));
      await tester.pump();
      await tester.tap(find.text('저장').last);
      await tester.pumpAndSettle();
      expect(cal.inserted.single['title'], '팀 회의');
      expect(cal.categories, {1: 'social'});
    });

    testWidgets('고치기: 분류 없음을 고르면 none 으로, 그대로면 건드리지 않는다', (tester) async {
      final event = {
        'id': 7,
        'title': '치과',
        'date': '2026-11-27',
        'time': '15:00',
        'category': null,
      };
      await open(tester, event: event);
      expect(
        tester.widget<ChoiceChip>(find.byKey(const Key('cat-auto'))).selected,
        isTrue,
      );
      expect(find.text('자동 · 건강'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('cat-none')));
      await tester.tap(find.byKey(const Key('cat-none')));
      await tester.pump();
      await tester.tap(find.text('저장').last);
      await tester.pumpAndSettle();
      expect(cal.categories, {7: 'none'});
    });
  });

  testWidgets('분류 시트 — 이름 고치기, 색 고르기, 더하기, 지우기', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.pumpWidget(
      _app(
        Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return const Scaffold(body: EventCategoriesSheet());
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    List<EventCategory> cats() => container.read(eventCategoriesProvider);

    // 기본 분류는 화면 언어 이름으로 보인다.
    expect(find.text('업무'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cat-name-work')), '회사');
    await tester.pump();
    expect(cats().first.name, '회사');

    await tester.tap(
      find
          .descendant(
            of: find.byKey(const Key('cat-row-work')),
            matching: find.byType(IconButton),
          )
          .first,
    );
    await tester.pump();
    final pink = eventCategoryPalette[5];
    await tester.tap(
      find.byKey(Key('cat-color-work-${pink.toARGB32().toRadixString(16)}')),
    );
    await tester.pump();
    expect(cats().first.color, pink);

    await tester.enterText(find.byKey(const Key('cat-new')), '동아리');
    await tester.tap(find.text('더하기'));
    await tester.pumpAndSettle();
    expect(cats().last.name, '동아리');

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('cat-row-study')),
        matching: find.byIcon(Icons.delete_outline),
      ),
    );
    await tester.pump();
    expect(cats().map((c) => c.key), isNot(contains('study')));
  });

  group('달력 칸', () {
    Widget month(Map<String, List<MonthEvent>> byDate, {double scale = 1}) =>
        MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MonthCalendar(
                month: DateTime(2026, 11),
                selected: DateTime(2026, 11, 26),
                weekdayLabels: const ['일', '월', '화', '수', '목', '금', '토'],
                eventDates: byDate.keys.toSet(),
                eventsByDate: byDate,
                onSelect: (_) {},
                onPrev: () {},
                onNext: () {},
              ),
            ),
          ),
        );

    testWidgets('일정 제목을 분류 색 띠로 두 줄까지, 넘치면 하나와 +n', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final blue = eventCategoryPalette[0];
      await tester.pumpWidget(
        month({
          '2026-11-12': [
            MonthEvent('팀 회의', color: blue),
            const MonthEvent('치과'),
          ],
          '2026-11-20': const [
            MonthEvent('하나'),
            MonthEvent('둘'),
            MonthEvent('셋'),
          ],
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('팀 회의'), findsOneWidget);
      expect(find.text('치과'), findsOneWidget);
      expect(find.text('하나'), findsOneWidget);
      expect(find.text('둘'), findsNothing);
      expect(find.text('+2'), findsOneWidget);
      // 띠 색이 분류 색이다.
      final stripe = find.descendant(
        of: find.ancestor(of: find.text('팀 회의'), matching: find.byType(Row)),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.color == blue,
        ),
      );
      expect(stripe, findsOneWidget);
      // 일정이 있는 주(12일·20일)만 제목 두 줄 높이, 나머지 세 주는 숫자만 들어가게 낮다.
      final grid = tester.getRect(find.byKey(const ValueKey('2026-11')));
      expect(
        grid.height,
        closeTo(
          MonthCalendar.cellHeight * 2 + MonthCalendar.emptyWeekHeight * 3,
          1,
        ),
      );
    });

    testWidgets('320dp·글자 200% 에서도 칸이 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        month({
          '2026-11-12': const [MonthEvent('아주 긴 일정 제목 회의'), MonthEvent('둘')],
          '2026-11-13': const [
            MonthEvent('a'),
            MonthEvent('b'),
            MonthEvent('c'),
          ],
        }, scale: 2),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('시간표 블록은 분류 색으로 옅게 칠한다', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final orange = eventCategoryPalette[2];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        home: Scaffold(
          body: TimeGrid(
            days: [DateTime(2026, 11, 26)],
            events: const [
              {
                'id': 1,
                'title': '강남 약속',
                'date': '2026-11-26',
                'time': '13:00',
              },
            ],
            selected: DateTime(2026, 11, 26),
            onTapEvent: (_) {},
            onSelectDay: (_) {},
            onPrev: () {},
            onNext: () {},
            now: DateTime(2026, 11, 26, 12),
            colorOf: (_) => orange,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final block = find.ancestor(
      of: find.textContaining('강남 약속'),
      matching: find.byType(Material),
    );
    final bg = tester.widget<Material>(block.first).color!;
    expect(bg, isNot(Colors.transparent));
    expect(
      find.descendant(
        of: block.first,
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.color == orange,
        ),
      ),
      findsOneWidget,
    );
  });
}

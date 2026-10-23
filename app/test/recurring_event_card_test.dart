// 캘린더 맨 위 '매주 반복으로 바꿀까요?' 카드 — 한 번에 하나, [바꾸기] 뒤 되돌리기, [아니요],
// 물을 것이 없으면 자리도 없음, 영어 문장, 캘린더 화면 안에서 320dp·글자 2배.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/data/recurring_events.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/recurring_event_card.dart';
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _gym = RecurringEventSeries(
  title: '헬스',
  weekday: DateTime.tuesday,
  time: '19:00',
  weeks: 3,
  latestId: 7,
  latestDate: '2026-10-13',
);

const _recycling = RecurringEventSeries(
  title: '분리수거',
  weekday: DateTime.thursday,
  time: null,
  weeks: 3,
  latestId: 9,
  latestDate: '2026-10-15',
);

/// 일정이 없는 저장소 — 카드 provider 가 일정 목록을 지켜본다.
class _Calendar extends CalendarRepository {
  @override
  Future<List<Map<String, dynamic>>> getAllEvents() async => const [];

  @override
  Future<List<Map<String, dynamic>>> getEventsByDate(String date) async =>
      const [];
}

class _Learning extends RecurringEventsLearning {
  _Learning(this.found) : super(calendar: _Calendar());

  final List<RecurringEventSeries> found;
  final converted = <RecurringEventSeries>[];
  final undone = <RecurringEventConversion>[];
  final dismissed = <RecurringEventSeries>[];

  @override
  Future<List<RecurringEventSeries>> detect({DateTime? now}) async => found;

  @override
  Future<void> dismiss(RecurringEventSeries s) async {
    dismissed.add(s);
    found.remove(s);
  }

  @override
  Future<RecurringEventConversion?> convert(
    RecurringEventSeries s, {
    Future<void> Function()? expand,
    DateTime? now,
  }) async {
    converted.add(s);
    found.remove(s);
    return RecurringEventConversion(
      series: s,
      maxIdBefore: 9,
      loggedBefore: const {},
      repeatBefore: 'none',
    );
  }

  @override
  Future<void> undo(RecurringEventConversion c) async {
    undone.add(c);
    found.insert(0, c.series);
  }
}

class _NoLengths extends EventDurationLearning {
  const _NoLengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

String _plain(String s) => s.replaceAll('⁠', '');

Finder _textContaining(String part) => find.byWidgetPredicate(
  (w) => w is Text && _plain(w.data ?? '').contains(part),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_Learning> pump(
    WidgetTester tester,
    List<RecurringEventSeries> found, {
    Locale locale = const Locale('ko'),
  }) async {
    final learning = _Learning(found);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recurringEventsLearningProvider.overrideWithValue(learning),
          calendarRepositoryProvider.overrideWithValue(_Calendar()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: const Scaffold(body: Column(children: [RecurringEventCard()])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return learning;
  }

  testWidgets('카드는 한 번에 하나, [바꾸기] 뒤 되돌리기로 원래대로', (tester) async {
    final learning = await pump(tester, [_gym, _recycling]);
    expect(_textContaining('매주 화요일 19:00 헬스 — 매주 반복으로 바꿀까요?'), findsOneWidget);
    expect(_textContaining('분리수거'), findsNothing, reason: '카드는 하나씩');

    await tester.tap(find.text('바꾸기'));
    await tester.pumpAndSettle();
    expect(learning.converted, [_gym]);
    expect(_textContaining('헬스 일정을 매주 화요일 19:00 반복으로 바꿨어요'), findsOneWidget);
    expect(
      _textContaining('매주 목요일 분리수거 — 매주 반복으로 바꿀까요?'),
      findsOneWidget,
      reason: '다음 일정이 이어서 뜨고, 종일 일정은 시각 없이',
    );

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(learning.undone.single.series, _gym);
    expect(_textContaining('매주 반복을 되돌렸어요'), findsOneWidget);
    expect(_textContaining('매주 화요일 19:00 헬스'), findsOneWidget);
  });

  testWidgets('[아니요]는 그 일정을 다시 묻지 않고, 물을 것이 없으면 자리도 없다', (tester) async {
    final learning = await pump(tester, [_gym]);
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    expect(learning.dismissed, [_gym]);
    expect(find.byType(Card), findsNothing);
    expect(_textContaining('이 일정은 다시 묻지 않을게요'), findsOneWidget);
  });

  testWidgets('영어 — 제목 뒤에 요일·시각', (tester) async {
    await pump(tester, [_gym], locale: const Locale('en'));
    expect(
      _textContaining('헬스 every Tuesday at 19:00 — make it repeat every week?'),
      findsOneWidget,
    );
    expect(find.text('Repeat weekly'), findsOneWidget);
  });

  group('캘린더 화면 안에서', () {
    Future<_Learning> pumpScreen(
      WidgetTester tester, {
      required String view,
      ThemeData? theme,
      Size size = const Size(320, 640),
      double textScale = 2,
    }) async {
      SharedPreferences.setMockInitialValues({'view_calendar': view});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final learning = _Learning([_gym]);
      await tester.pumpWidget(
        ProviderScope(
          // 새 컨테이너 — 한 테스트에서 다시 그려도 뷰 설정을 처음부터 읽는다.
          key: UniqueKey(),
          overrides: [
            recurringEventsLearningProvider.overrideWithValue(learning),
            calendarRepositoryProvider.overrideWithValue(_Calendar()),
            eventDurationLearningProvider.overrideWithValue(const _NoLengths()),
          ],
          child: MaterialApp(
            theme: theme ?? AppTheme.light(),
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const CalendarScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return learning;
    }

    /// 주·3일 격자의 시간 칸이 보이는 높이.
    double hoursHeight(WidgetTester tester) => tester
        .getRect(
          find.descendant(
            of: find.byType(TimeGrid),
            matching: find.byType(SingleChildScrollView),
          ),
        )
        .height;

    for (final (palette, dark) in [
      (ThemePalette.classic, false),
      (ThemePalette.classic, true),
      (ThemePalette.coralMocha, false),
      (ThemePalette.coralMocha, true),
    ]) {
      final tag = '${palette.name}${dark ? ' 다크' : ''}';
      final theme = dark
          ? AppTheme.dark(palette: palette)
          : AppTheme.light(palette: palette);
      testWidgets('320dp·글자 2배 — 월·목록 뷰는 [바꾸기]에 닿고, 격자는 두 시간 칸을 지킨다 — $tag', (
        tester,
      ) async {
        for (final view in ['month', 'list']) {
          final learning = await pumpScreen(tester, view: view, theme: theme);
          expect(tester.takeException(), isNull, reason: view);
          final convert = find.text('바꾸기');
          final r = tester.getRect(convert);
          expect(r.right, lessThanOrEqualTo(320), reason: view);
          expect(r.bottom, lessThanOrEqualTo(640), reason: view);
          await tester.tap(convert);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: view);
          expect(learning.converted, [_gym], reason: view);
        }
        for (final view in ['week', 'threeDay']) {
          await pumpScreen(tester, view: view, theme: theme);
          expect(tester.takeException(), isNull, reason: view);
          expect(find.byTooltip('지난주 일정 가져오기'), findsOneWidget);
          expect(
            hoursHeight(tester),
            greaterThanOrEqualTo(2 * TimeGrid.hourHeight),
            reason: '$view — 카드가 격자를 밀어내지 않는다',
          );
        }
      });
    }

    testWidgets('보통 글자면 주·3일 뷰에서도 격자 위에서 묻는다', (tester) async {
      for (final view in ['week', 'threeDay']) {
        final learning = await pumpScreen(tester, view: view, textScale: 1);
        expect(tester.takeException(), isNull, reason: view);
        await tester.tap(find.text('바꾸기'));
        await tester.pumpAndSettle();
        expect(learning.converted, [_gym], reason: view);
      }
    });

    testWidgets('짧은 화면·큰 글자의 주·3일 뷰는 카드를 빼고 격자를 그린다(월 뷰에서는 묻는다)', (
      tester,
    ) async {
      const short = Size(320, 480);
      for (final view in ['week', 'threeDay']) {
        await pumpScreen(tester, view: view, size: short);
        expect(tester.takeException(), isNull, reason: view);
        // 뺀 카드는 그리지도, 눌리지도, 읽히지도 않는다.
        expect(find.text('바꾸기').hitTestable(), findsNothing, reason: view);
        expect(find.bySemanticsLabel('바꾸기'), findsNothing, reason: view);
        expect(
          hoursHeight(tester),
          greaterThanOrEqualTo(2 * TimeGrid.hourHeight),
        );
      }
      await pumpScreen(tester, view: 'month', size: short);
      expect(tester.takeException(), isNull);
      expect(find.text('바꾸기').hitTestable(), findsOneWidget);
      expect(find.bySemanticsLabel('바꾸기'), findsOneWidget);
    });
  });
}

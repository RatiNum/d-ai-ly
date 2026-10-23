// 일정 간편 입력 시트 — 제목 타일(자주 쓰는 제목 → 템플릿 → 직접 입력) → 날짜·시각·길이·반복·
// 알림 칩 → 저장, 되돌리기. 아무것도 안 누르면 오늘 종일. 평소 길이 칩. 자세히 입력은 폼으로.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/calendar/widgets/quick_event_sheet.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];
  final deleted = <int>[];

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
    inserted.add({
      'title': title,
      'date': date,
      'time': time,
      'end_time': endTime,
      'repeat': repeat,
      'alarm_yn': alarmYn,
    });
    return 100 + inserted.length;
  }

  @override
  Future<void> deleteEvent(int id) async => deleted.add(id);
}

/// 자주 쓰는 제목을 정해 두는 학습.
class _Titles extends EventTitlesLearning {
  const _Titles(this.titles);

  final List<String> titles;

  @override
  Future<List<String>> frequent() async => titles;
}

/// 배운 길이를 정해 두는 학습. 앱이 둔 끝이라 학습에서 뺄 일정은 [_noted] 에.
class _Lengths extends EventDurationLearning {
  const _Lengths(this.lengths);

  final EventLengths lengths;

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => lengths;

  @override
  Future<void> noteFilled(Iterable<AppliedRecord> applied) async {
    _noted.addAll([for (final r in applied) (r.id, r.usualMinutes)]);
  }
}

late _Calendar _cal;
final _noted = <(int?, int?)>[];

List<Override> _overrides({
  List<String> titles = const [],
  EventLengths lengths = const EventLengths(),
}) => [
  calendarRepositoryProvider.overrideWithValue(_cal),
  calendarEventsProvider.overrideWith((ref) async => const []),
  todayEventsProvider.overrideWith((ref) async => const []),
  eventTitlesLearningProvider.overrideWithValue(_Titles(titles)),
  eventDurationLearningProvider.overrideWithValue(_Lengths(lengths)),
];

Future<void> _open(
  WidgetTester tester, {
  DateTime? initialDate,
  List<String> titles = const [],
  EventLengths lengths = const EventLengths(),
  Size size = const Size(400, 900),
  double textScale = 1,
  ThemeData? theme,
  Locale locale = const Locale('ko'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(titles: titles, lengths: lengths),
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            alwaysUse24HourFormat: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    QuickEventSheet.show(context, initialDate: initialDate),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 타일 — 이름이 두 줄로 갈 때 어절 결합자(keepAll)가 끼어도 같은 이름으로 찾는다.
Finder _tile(String label) => find.ancestor(
  of: find.byWidgetPredicate(
    (w) => w is Text && w.data?.replaceAll('\u2060', '') == label,
  ),
  matching: find.byType(InkWell),
);

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

/// 시각 칩은 글자가 '9' 처럼 오전·오후에 겹쳐 읽어 주는 이름으로 찾는다.
Finder _hourChip(String semantics) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == semantics),
  matching: find.byType(ChoiceChip),
);

bool _selected(WidgetTester tester, Finder chip) =>
    tester.widget<ChoiceChip>(chip).selected;

bool _enabled(WidgetTester tester, Finder chip) =>
    tester.widget<ChoiceChip>(chip).onSelected != null;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _summary(String text) => find.text(keepAll(text));

Finder get _saveButton => find.widgetWithText(FilledButton, '저장');

const _templates = [
  '회의',
  '약속',
  '식사',
  '운동',
  '병원',
  '수업',
  '공부',
  '생일',
  '여행',
  '미용',
  '쇼핑',
  '기타',
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _cal = _Calendar();
    _noted.clear();
    // 10월 21일(수) 아침.
    appClock = () => DateTime(2026, 10, 21, 9);
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('타일을 누르고 바로 저장하면 오늘 종일 일정 — 시각은 지어내지 않는다', (tester) async {
    await _open(tester);
    expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);
    for (final t in _templates) {
      expect(_tile(t), findsOneWidget, reason: t);
    }
    expect(_tile('직접 입력'), findsOneWidget);

    await _tap(tester, _tile('회의'));
    expect(_summary('오늘 · 종일'), findsOneWidget);
    expect(_selected(tester, _chip('오늘')), isTrue);
    expect(_selected(tester, _chip('종일')), isTrue);
    expect(_selected(tester, _chip('반복 없음')), isTrue);
    expect(find.text('30분'), findsNothing, reason: '시각이 없으면 길이 칩도 없다');

    await _tap(tester, _saveButton);
    expect(_cal.inserted.single, {
      'title': '회의',
      'date': '2026-10-21',
      'time': null,
      'end_time': null,
      'repeat': 'none',
      'alarm_yn': 0,
    });
    expect(_noted, isEmpty);
    expect(find.byType(QuickEventSheet), findsNothing);
    expect(find.text(keepAll('회의 일정을 저장했어요')), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_cal.deleted, [101]);
    expect(find.text(keepAll('일정 저장을 되돌렸어요')), findsOneWidget);
  });

  testWidgets('날짜·시각·길이·반복·알림을 칩으로 — 반 시각은 시와 :30 두 번', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('운동'));
    // 오늘(수)·내일·모레 다음의 요일 칩 닷새.
    for (final d in ['내일', '모레', '토', '일', '월', '화', '수', '날짜 고르기']) {
      expect(_chip(d), findsOneWidget, reason: d);
    }
    expect(_chip('목'), findsNothing, reason: '목요일은 내일이다');
    await _tap(tester, _chip('토'));
    expect(_summary('10월 24일 (토) · 종일'), findsOneWidget);

    await _tap(tester, _hourChip('오후 2시'));
    expect(
      _summary('10월 24일 (토) · 14:00~15:00'),
      findsOneWidget,
      reason: '끝은 1시간 뒤',
    );
    expect(_selected(tester, _chip('1시간')), isTrue);
    expect(_selected(tester, _chip('종일')), isFalse);
    await _tap(tester, find.text(':30'));
    expect(_summary('10월 24일 (토) · 14:30~15:30'), findsOneWidget);
    await _tap(tester, _chip('2시간'));
    expect(_summary('10월 24일 (토) · 14:30~16:30'), findsOneWidget);
    await _tap(tester, _chip('매주'));
    await _tap(tester, find.byType(SwitchListTile));
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single, {
      'title': '운동',
      'date': '2026-10-24',
      'time': '14:30',
      'end_time': '16:30',
      'repeat': 'weekly',
      'alarm_yn': 1,
    });
    expect(_noted, isEmpty, reason: '직접 고른 길이는 길이 학습 재료');
  });

  testWidgets('길이를 고르지 않은 1시간 끝은 앱이 둔 값이라 길이 학습에 넣지 않는다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('병원'));
    await _tap(tester, _hourChip('오전 10시'));
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['time'], '10:00');
    expect(_cal.inserted.single['end_time'], '11:00');
    expect(_noted, [(101, 60)]);
  });

  testWidgets('고른 시각을 다시 누르거나 종일을 누르면 종일로 돌아간다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('식사'));
    await _tap(tester, _hourChip('오후 12시'));
    expect(_summary('오늘 · 12:00~13:00'), findsOneWidget);
    await _tap(tester, _hourChip('오후 12시'));
    expect(_summary('오늘 · 종일'), findsOneWidget);
    await _tap(tester, _hourChip('오전 7시'));
    await _tap(tester, _chip('종일'));
    expect(_summary('오늘 · 종일'), findsOneWidget);
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['time'], isNull);
  });

  testWidgets('자주 쓰는 제목이 템플릿 앞에 오고, 같은 이름의 템플릿은 한 번만', (tester) async {
    await _open(tester, titles: ['팀 회의', '헬스', '회의']);
    expect(_tile('팀 회의'), findsOneWidget);
    expect(_tile('회의'), findsOneWidget, reason: '자주 쓰는 제목으로 한 번만');
    expect(
      tester.getTopLeft(_tile('팀 회의')).dy,
      lessThanOrEqualTo(tester.getTopLeft(_tile('약속')).dy),
    );
    expect(
      tester.getTopLeft(_tile('팀 회의')).dx,
      lessThan(tester.getTopLeft(_tile('헬스')).dx),
    );
    await _tap(tester, _tile('팀 회의'));
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['title'], '팀 회의');
  });

  testWidgets('평소 길이를 배운 제목이면 평소 칩이 맨 앞에 켜져 있고 끝도 그 길이', (tester) async {
    await _open(
      tester,
      titles: ['헬스'],
      lengths: const EventLengths(byTitle: {'헬스': 90}),
    );
    await _tap(tester, _tile('헬스'));
    expect(find.textContaining('평소'), findsNothing, reason: '시각을 고르기 전');
    await _tap(tester, _hourChip('오전 7시'));
    expect(_selected(tester, _chip('평소 1시간 30분')), isTrue);
    expect(
      tester.getTopLeft(_chip('평소 1시간 30분')).dx,
      lessThan(tester.getTopLeft(_chip('30분')).dx),
    );
    expect(_summary('오늘 · 07:00~08:30'), findsOneWidget);
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['end_time'], '08:30');
    expect(_noted, [(101, 90)], reason: '평소 길이로 둔 끝도 앱이 둔 값');

    _cal.inserted.clear();
    _noted.clear();
    await _open(
      tester,
      titles: ['헬스'],
      lengths: const EventLengths(byTitle: {'헬스': 60}),
    );
    await _tap(tester, _tile('헬스'));
    await _tap(tester, _hourChip('오전 7시'));
    expect(_chip('평소 1시간'), findsOneWidget);
    expect(_chip('1시간'), findsNothing, reason: '고정 칩과 같으면 한 번만');
    await _tap(tester, _chip('30분'));
    expect(_summary('오늘 · 07:00~07:30'), findsOneWidget);
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['end_time'], '07:30');
    expect(_noted, isEmpty);
  });

  testWidgets('자정을 넘기는 길이는 고를 수 없고, 시각을 옮겨 넘기게 되면 끝을 비운다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('약속'));
    await _tap(tester, _hourChip('오후 10시'));
    expect(_enabled(tester, _chip('1시간')), isTrue);
    expect(_enabled(tester, _chip('2시간')), isFalse);
    expect(_summary('오늘 · 22:00~23:00'), findsOneWidget);
    await _tap(tester, find.text(':30'));
    expect(_summary('오늘 · 22:30~23:30'), findsOneWidget, reason: '아직 앱이 둔 1시간');
    await _tap(tester, _chip('1시간'));
    await _tap(tester, _hourChip('오후 9시'));
    expect(
      _summary('오늘 · 21:30~22:30'),
      findsOneWidget,
      reason: '직접 고른 길이는 따라간다',
    );
    await _tap(tester, _chip('2시간'));
    expect(_summary('오늘 · 21:30~23:30'), findsOneWidget);
    await _tap(tester, _hourChip('오후 10시'));
    expect(
      _summary('오늘 · 22:30'),
      findsOneWidget,
      reason: '2시간은 자정을 넘겨 끝을 비운다',
    );
    for (final c in ['30분', '1시간']) {
      expect(_selected(tester, _chip(c)), isFalse, reason: c);
    }
    expect(_enabled(tester, _chip('2시간')), isFalse);
    await _tap(tester, _chip('1시간'));
    expect(_summary('오늘 · 22:30~23:30'), findsOneWidget);
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['time'], '22:30');
    expect(_cal.inserted.single['end_time'], '23:30');
  });

  testWidgets('직접 입력 — 칸에 친 제목으로 2단계', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('직접 입력'));
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '치과 검진');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('치과 검진'), findsOneWidget, reason: '2단계 머리');
    expect(_summary('오늘 · 종일'), findsOneWidget);
    await _tap(tester, _chip('내일'));
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['title'], '치과 검진');
    expect(_cal.inserted.single['date'], '2026-10-22');
    expect(find.text(keepAll('치과 검진 일정을 저장했어요')), findsOneWidget);
  });

  testWidgets('빈 제목으로는 2단계로 가지 않고, 뒤로 가면 고른 날짜는 남는다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('직접 입력'));
    await tester.tap(find.byTooltip('다음'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(_saveButton, findsNothing);
    await _tap(tester, _tile('쇼핑'));
    await _tap(tester, _chip('모레'));
    await _tap(tester, find.byTooltip('제목 다시 고르기'));
    expect(_tile('여행'), findsOneWidget);
    await _tap(tester, _tile('여행'));
    expect(_selected(tester, _chip('모레')), isTrue);
  });

  testWidgets('자세히 입력은 고른 제목·날짜·시각·끝을 채운 일정 폼을 연다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('회의'));
    await _tap(tester, _chip('내일'));
    await _tap(tester, _hourChip('오전 9시'));
    await _tap(tester, _chip('2시간'));
    await _tap(tester, find.text('자세히 입력'));
    expect(find.byType(QuickEventSheet), findsNothing);
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(find.text('일정 추가'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '회의',
    );
    expect(find.text('10월 22일 (목)'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('~11:00'), findsOneWidget);
    expect(_cal.inserted, isEmpty);
  });

  testWidgets('1단계의 자세히 입력은 날짜만(초기값) 넘기고, 친 글이 있으면 제목으로', (tester) async {
    await _open(tester, initialDate: DateTime(2026, 10, 30));
    await _tap(tester, find.text('자세히 입력'));
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(find.text('10월 30일 (금)'), findsOneWidget);
    expect(find.text('종일'), findsOneWidget, reason: '시각은 지어내지 않는다');
  });

  testWidgets('초기 날짜가 칩에 없으면 날짜 고르기 칩이 그 날짜로 켜져 있다', (tester) async {
    await _open(tester, initialDate: DateTime(2026, 11, 3));
    await _tap(tester, _tile('생일'));
    expect(_chip('날짜 고르기'), findsNothing);
    expect(_selected(tester, _chip('11월 3일 (화)')), isTrue);
    expect(_summary('11월 3일 (화) · 종일'), findsOneWidget);
    await _tap(tester, _chip('오늘'));
    expect(_chip('날짜 고르기'), findsOneWidget);
    await _tap(tester, _saveButton);
    expect(_cal.inserted.single['date'], '2026-10-21');
  });

  testWidgets('캘린더 탭의 + 는 간편 입력 시트를 연다', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const CalendarScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('일정 추가'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickEventSheet), findsOneWidget);
    expect(find.byType(EventFormSheet), findsNothing);
    expect(_tile('회의'), findsOneWidget);
  });

  testWidgets('영어 — 템플릿·날짜·시각 칩', (tester) async {
    await _open(tester, locale: const Locale('en'));
    for (final t in ['Meeting', 'Workout', 'Other', 'Type a title']) {
      expect(_tile(t), findsOneWidget, reason: t);
    }
    await _tap(tester, _tile('Meeting'));
    for (final c in [
      'Today',
      'Tomorrow',
      'Sat',
      'Wed',
      'Pick a date',
      'All day',
    ]) {
      expect(_chip(c), findsOneWidget, reason: c);
    }
    expect(find.text('AM'), findsOneWidget);
    expect(find.text('PM'), findsOneWidget);
    await _tap(tester, _hourChip('3 PM'));
    expect(_chip('1 hr'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(_cal.inserted.single['time'], '15:00');
    expect(find.text(keepAll("Saved event 'Meeting'")), findsOneWidget);
  });

  group('접근성', () {
    testWidgets('제목 타일은 이름 붙은 버튼이고 시각 칩은 오전·오후를 읽어 준다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      expect(
        tester.getSemantics(_tile('회의')),
        matchesSemantics(
          label: '회의',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      final size = tester.getSize(_tile('회의'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      await _tap(tester, _tile('회의'));
      expect(find.bySemanticsLabel('오전 9시'), findsOneWidget);
      expect(find.bySemanticsLabel('오후 9시'), findsOneWidget);
      handle.dispose();
    });

    for (final palette in ThemePalette.values) {
      for (final dark in [false, true]) {
        final theme = dark
            ? AppTheme.dark(palette: palette)
            : AppTheme.light(palette: palette);
        testWidgets(
          '320x640·글자 200% ${palette.name} ${dark ? '다크' : '라이트'} 에서 넘치지 않고 저장에 닿는다',
          (tester) async {
            await _open(
              tester,
              titles: ['주간 기획 회의'],
              lengths: const EventLengths(byTitle: {'주간 기획 회의': 90}),
              size: const Size(320, 640),
              textScale: 2,
              theme: theme,
            );
            expect(tester.takeException(), isNull);
            await _tap(tester, _tile('직접 입력'));
            expect(tester.takeException(), isNull);
            await _tap(tester, _tile('주간 기획 회의'));
            expect(tester.takeException(), isNull);
            await _tap(tester, _chip('월'));
            await _tap(tester, _hourChip('오후 10시'));
            expect(_selected(tester, _chip('평소 1시간 30분')), isTrue);
            await _tap(tester, find.text(':30'));
            expect(tester.takeException(), isNull);
            // 22:30 에서 1시간 30분은 자정이라 못 고르고, 앱이 둔 길이는 1시간으로.
            expect(_enabled(tester, _chip('평소 1시간 30분')), isFalse);
            expect(_selected(tester, _chip('1시간')), isTrue);
            await _tap(tester, _chip('매월'));
            await _tap(tester, find.byType(SwitchListTile));
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(_saveButton);
            await tester.pumpAndSettle();
            expect(_saveButton.hitTestable(), findsOneWidget);
            await _tap(tester, _saveButton);
            expect(_cal.inserted.single, {
              'title': '주간 기획 회의',
              'date': '2026-10-26',
              'time': '22:30',
              'end_time': '23:30',
              'repeat': 'monthly',
              'alarm_yn': 1,
            });
            expect(_noted, [(101, 60)], reason: '앱이 둔 1시간은 학습에 넣지 않는다');
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}

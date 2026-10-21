// 일정 폼 — '오늘·내일·모레' 날짜 칩, 시작 시각에서 끝을 정하는 길이 칩(30분·1시간·2시간),
// 이 제목의 평소 길이를 배웠으면 맨 앞의 '평소 …' 칩. 시작을 옮기면 끝도 같은 길이로 따라간다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];
  final updated = <Map<String, Object?>>[];
  final ends = <(int, String?)>[];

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
    });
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
  }) async => updated.add({
    'id': id,
    'date': date,
    'time': time,
    'clearTime': clearTime,
  });

  @override
  Future<void> setEndTime(int id, String? endTime) async =>
      ends.add((id, endTime));
}

/// 배운 길이를 정해 두는 학습. 앱이 둔 끝이라 학습에서 뺄 일정은 [_noted] 에.
class _Lengths extends EventDurationLearning {
  const _Lengths(this.lengths, {this.enabled = true});

  final EventLengths lengths;
  final bool enabled;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<EventLengths> learned() async => lengths;

  @override
  Future<void> noteFilled(Iterable<AppliedRecord> applied) async {
    _noted.addAll([for (final r in applied) (r.id, r.usualMinutes)]);
  }
}

late _Calendar _cal;
final _noted = <(int?, int?)>[];

Future<void> _open(
  WidgetTester tester, {
  DateTime? initialDate,
  TimeOfDay? initialTime,
  Map<String, dynamic>? event,
  EventLengths lengths = const EventLengths(),
  bool learningOn = true,
  Locale locale = const Locale('ko'),
}) async {
  tester.view.physicalSize = const Size(420, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(_cal),
        calendarEventsProvider.overrideWith((ref) async => const []),
        todayEventsProvider.overrideWith((ref) async => const []),
        eventDurationLearningProvider.overrideWithValue(
          _Lengths(lengths, enabled: learningOn),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        // 시각 고르기를 24시간 입력으로 몰기 쉽게.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => EventFormSheet.show(
                context,
                initialDate: initialDate,
                initialTime: initialTime,
                event: event,
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).selected;

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).onSelected != null;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) => _tap(tester, find.text('저장'));

/// 열린 시각 고르기에 24시간 [hour]:[minute] 을 넣고 확인.
Future<void> _enterTime(WidgetTester tester, int hour, int minute) async {
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await tester.pumpAndSettle();
  final fields = find.descendant(
    of: find.byType(Dialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.at(0), '$hour');
  await tester.enterText(fields.at(1), minute.toString().padLeft(2, '0'));
  await tester.tap(find.text('확인'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _cal = _Calendar();
    _noted.clear();
    // 10월 7일(수).
    appClock = () => DateTime(2026, 10, 7, 9);
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('내일·모레 칩으로 날짜를 고르고, 종일 일정에는 끝 시각 줄이 없다', (tester) async {
    await _open(tester);
    expect(_selected(tester, '오늘'), isTrue);
    expect(find.text('끝 시각'), findsNothing, reason: '시작 시각이 없으면 끝도 없다');
    await tester.enterText(find.byType(TextField).first, '병원');
    await _tap(tester, _chip('모레'));
    expect(_selected(tester, '모레'), isTrue);
    expect(find.text('10월 9일 (금)'), findsOneWidget);
    await _tap(tester, _chip('내일'));
    await _save(tester);
    expect(_cal.inserted.single, {
      'title': '병원',
      'date': '2026-10-08',
      'time': null,
      'end_time': null,
    });
  });

  testWidgets('길이 칩은 시작 시각에서 끝을 정한다', (tester) async {
    await _open(
      tester,
      initialDate: DateTime(2026, 10, 7),
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    expect(find.text('~11:00'), findsOneWidget, reason: '처음엔 1시간 뒤');
    expect(_selected(tester, '1시간'), isTrue);
    await tester.enterText(find.byType(TextField).first, '스터디');
    await _tap(tester, _chip('30분'));
    expect(find.text('~10:30'), findsOneWidget);
    expect(_selected(tester, '30분'), isTrue);
    expect(_selected(tester, '1시간'), isFalse);
    await _tap(tester, _chip('2시간'));
    expect(find.text('~12:00'), findsOneWidget);
    await _save(tester);
    expect(_cal.inserted.single['time'], '10:00');
    expect(_cal.inserted.single['end_time'], '12:00');
    expect(_noted, isEmpty, reason: '직접 고른 끝은 길이 학습 재료');
  });

  testWidgets('시간 칸에서 연 끝을 그대로 저장하면 그 끝은 길이 학습에 넣지 않는다', (tester) async {
    await _open(
      tester,
      initialDate: DateTime(2026, 10, 7),
      initialTime: const TimeOfDay(hour: 15, minute: 30),
    );
    await tester.enterText(find.byType(TextField).first, '치과');
    await _save(tester);
    expect(_cal.inserted.single['time'], '15:30', reason: '누른 칸의 시각 그대로');
    expect(_cal.inserted.single['end_time'], '16:30');
    expect(_noted, [(1, 60)]);
  });

  testWidgets('평소 길이를 배운 제목이면 맨 앞에 평소 칩, 끝도 그 길이로 맞춘다', (tester) async {
    await _open(
      tester,
      initialDate: DateTime(2026, 10, 7),
      initialTime: const TimeOfDay(hour: 7, minute: 0),
      lengths: const EventLengths(byTitle: {'헬스': 90}, byWord: {'회의': 60}),
    );
    expect(find.textContaining('평소'), findsNothing, reason: '제목을 쓰기 전');
    await tester.enterText(find.byType(TextField).first, '헬스');
    await tester.pumpAndSettle();
    expect(_chip('평소 1시간 30분'), findsOneWidget);
    expect(_selected(tester, '평소 1시간 30분'), isTrue);
    expect(find.text('~08:30'), findsOneWidget, reason: '끝을 고르기 전이면 평소 길이로');
    expect(
      tester.getTopLeft(_chip('평소 1시간 30분')).dx,
      lessThan(tester.getTopLeft(_chip('30분')).dx),
    );
    await _save(tester);
    expect(_cal.inserted.single['end_time'], '08:30');
    expect(_noted, [(1, 90)], reason: '평소 길이로 둔 끝도 앱이 둔 값');
  });

  testWidgets('평소 길이가 고정 칩과 같으면 한 번만, 끝을 직접 정했으면 제목이 바뀌어도 그대로', (tester) async {
    await _open(
      tester,
      initialDate: DateTime(2026, 10, 7),
      initialTime: const TimeOfDay(hour: 14, minute: 0),
      lengths: const EventLengths(byWord: {'회의': 60, '헬스': 90}),
    );
    await _tap(tester, _chip('2시간'));
    await tester.enterText(find.byType(TextField).first, '팀 회의');
    await tester.pumpAndSettle();
    expect(_chip('평소 1시간'), findsOneWidget);
    expect(_chip('1시간'), findsNothing);
    expect(find.text('~16:00'), findsOneWidget, reason: '직접 고른 끝은 그대로');
    await _tap(tester, _chip('평소 1시간'));
    expect(find.text('~15:00'), findsOneWidget);
  });

  testWidgets('학습을 끄면 평소 칩이 없다', (tester) async {
    await _open(
      tester,
      initialTime: const TimeOfDay(hour: 7, minute: 0),
      lengths: const EventLengths(byTitle: {'헬스': 90}),
      learningOn: false,
    );
    await tester.enterText(find.byType(TextField).first, '헬스');
    await tester.pumpAndSettle();
    expect(find.textContaining('평소'), findsNothing);
    expect(find.text('~08:00'), findsOneWidget);
  });

  testWidgets('자정을 넘기는 길이는 고를 수 없다', (tester) async {
    await _open(tester, initialTime: const TimeOfDay(hour: 23, minute: 0));
    expect(find.text('끝 시각'), findsOneWidget, reason: '1시간 뒤가 자정이라 끝을 비워 둔다');
    expect(_enabled(tester, '30분'), isTrue);
    expect(_enabled(tester, '1시간'), isFalse);
    expect(_enabled(tester, '2시간'), isFalse);
  });

  group('수정', () {
    const event = {
      'id': 3,
      'title': '팀 회의',
      'date': '2026-10-07',
      'time': '10:00',
      'end_time': '11:30',
      'repeat': 'none',
      'alarm_yn': 0,
    };

    testWidgets('끝 시각을 보여 주고, 길이 칩으로 바꾸면 끝만 다시 저장한다', (tester) async {
      await _open(tester, event: event);
      expect(find.text('~11:30'), findsOneWidget);
      for (final c in ['30분', '1시간', '2시간']) {
        expect(_selected(tester, c), isFalse, reason: c);
      }
      await _tap(tester, _chip('2시간'));
      await _save(tester);
      expect(_cal.updated.single['time'], '10:00');
      expect(_cal.ends.single, (3, '12:00'));
    });

    testWidgets('아무것도 안 바꾸면 끝 시각을 건드리지 않는다', (tester) async {
      await _open(tester, event: event);
      await _save(tester);
      expect(_cal.updated, hasLength(1));
      expect(_cal.ends, isEmpty);
    });

    testWidgets('끝 시각 빼기·시간 지우기는 끝도 지운다', (tester) async {
      await _open(tester, event: event);
      await _tap(tester, find.byTooltip('끝 시각 빼기'));
      expect(find.text('끝 시각'), findsOneWidget);
      await _save(tester);
      expect(_cal.ends.single, (3, null));

      _cal.ends.clear();
      _cal.updated.clear();
      await _open(tester, event: event);
      await _tap(tester, find.byTooltip('시간 지우기'));
      expect(find.text('끝 시각'), findsNothing);
      await _save(tester);
      expect(_cal.updated.single['clearTime'], isTrue);
      expect(_cal.ends.single, (3, null));
    });

    testWidgets('시작을 옮기면 끝도 같은 길이만큼 따라간다', (tester) async {
      await _open(tester, event: event);
      await _tap(tester, find.text('10:00'));
      await _enterTime(tester, 14, 0);
      expect(find.text('~15:30'), findsOneWidget);
      await _save(tester);
      expect(_cal.updated.single['time'], '14:00');
      expect(_cal.ends.single, (3, '15:30'));
    });

    testWidgets('끝을 시작보다 이르게 고르면 알리고 그대로 둔다', (tester) async {
      await _open(tester, event: event);
      await _tap(tester, find.text('~11:30'));
      await _enterTime(tester, 9, 0);
      final error = find.text(keepAll('끝 시각은 시작보다 늦어야 해요'));
      expect(error, findsOneWidget);
      expect(find.text('~11:30'), findsOneWidget);
      await _tap(tester, find.text('~11:30'));
      await _enterTime(tester, 12, 15);
      expect(error, findsNothing);
      await _save(tester);
      expect(_cal.ends.single, (3, '12:15'));
    });
  });

  testWidgets('좁은 화면에 큰 글자(320dp·200%)에서도 끝 시각 줄이 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarRepositoryProvider.overrideWithValue(_cal),
          eventDurationLearningProvider.overrideWithValue(
            const _Lengths(EventLengths(byTitle: {'헬스': 90})),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => EventFormSheet.show(
                  context,
                  initialTime: const TimeOfDay(hour: 7, minute: 0),
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '헬스');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_chip('평소 1시간 30분'), findsOneWidget);
    await tester.ensureVisible(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('저장').hitTestable(), findsOneWidget);
  });

  testWidgets('영어 — 날짜 칩과 길이 칩', (tester) async {
    await _open(
      tester,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      lengths: const EventLengths(byTitle: {'gym': 90}),
      locale: const Locale('en'),
    );
    await tester.enterText(find.byType(TextField).first, 'Gym');
    await tester.pumpAndSettle();
    for (final label in [
      'Today',
      'Tomorrow',
      'In 2 days',
      'Usual 1 hr 30 min',
      '30 min',
      '1 hr',
      '2 hr',
    ]) {
      expect(_chip(label), findsOneWidget, reason: label);
    }
  });
}

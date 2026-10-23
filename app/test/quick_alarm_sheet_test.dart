// 알람 간편 입력 시트 — 최근 알람 타일로 두 번 만에 다시 맞추기, 이름 → 시·분 → 맞추기와
// 되돌리기, 10분 뒤, 요일 고르기, 오늘·내일(지난 시각은 내일), 맞추지 못하면 시트를 연 채 알리기,
// 이미 켜진 같은 알람, 고치기(원래 알람을 끄고 새로)와 되돌리기, 간편 입력 칩 줄, 좁은 폭·큰 글자.
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/alarms/data/alarm_scheduler.dart';
import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/alarms/widgets/quick_alarm_sheet.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/features/quick/quick_entry.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/alarm_provider.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/quick/quick_kind_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 알림 예약·취소를 남긴다. [ok] 가 false 면 예약이 실패한다(알림을 못 쓰는 기기·권한 거부).
class _Platform {
  bool ok = true;
  final once = <(int, String, DateTime)>[];
  final repeating = <(int, String, String, String?)>[];
  final cancelled = <int>[];

  AlarmPlatform get platform => AlarmPlatform(
    schedule: ({required id, required label, required time, repeat}) async {
      repeating.add((id, label, time, repeat));
      return ok;
    },
    scheduleOnce: ({required id, required label, required when}) async {
      once.add((id, label, when));
      return ok;
    },
    cancel: (id) async => cancelled.add(id),
  );
}

class _Calendar extends CalendarRepository {}

class _Titles extends EventTitlesLearning {
  const _Titles();

  @override
  Future<List<String>> frequent() async => const [];
}

class _Lengths extends EventDurationLearning {
  const _Lengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

late _Platform _p;

/// 10월 23일(금) 아침 9시.
final _now = DateTime(2026, 10, 23, 9);

Future<void> _open(
  WidgetTester tester, {
  SavedAlarm? edit,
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
      overrides: [
        alarmPlatformProvider.overrideWithValue(_p.platform),
        alarmClockProvider.overrideWithValue(() => _now),
        calendarRepositoryProvider.overrideWithValue(_Calendar()),
        calendarEventsProvider.overrideWith((ref) async => const []),
        todayEventsProvider.overrideWith((ref) async => const []),
        eventTitlesLearningProvider.overrideWithValue(const _Titles()),
        eventDurationLearningProvider.overrideWithValue(const _Lengths()),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => edit == null
                    ? openQuickEntry(context, QuickEntryKind.alarm)
                    : QuickAlarmSheet.show(context, edit: edit),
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

/// 글자 — 어절 결합자(keepAll)가 끼어도 같은 글자로 찾는다.
Finder _text(String text) => find.byWidgetPredicate(
  (w) =>
      w is Text &&
      w.data?.replaceAll('\u2060', '').replaceAll('\u00A0', ' ') == text,
);

/// 이름(또는 최근 타일의 시각)이 든 타일.
Finder _tile(String label) =>
    find.ancestor(of: _text(label), matching: find.byType(InkWell));

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

/// 시·분 칩은 글자가 겹쳐('10') 읽어 주는 이름으로 찾는다.
Finder _spoken(String semantics) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == semantics),
  matching: find.byType(ChoiceChip),
);

Finder _day(String label) => find.widgetWithText(FilterChip, label);

bool _selected(WidgetTester tester, Finder chip) =>
    tester.widget<ChoiceChip>(chip).selected;

bool _enabled(WidgetTester tester, Finder chip) =>
    tester.widget<ChoiceChip>(chip).onSelected != null;

Finder _summary(String text) => _text(text);

Finder _button(String label) =>
    find.widgetWithText(FilledButton, keepAll(label));

Finder get _save => _button('맞추기');

bool _canSave(WidgetTester tester) =>
    tester.widget<FilledButton>(_save).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<List<SavedAlarm>> _live() => AlarmStore().all(now: _now);

List<int> _offIds(int id) => [id, for (var d = 1; d <= 7; d++) id * 10 + d];

const _templates = ['기상', '약 먹기', '출발', '물 마시기', '운동', '공부', '회의', '기타'];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _p = _Platform();
  });

  testWidgets('이름 → 시·분 → 맞추기, 되돌리면 끈다 — 9시에 고른 7시는 내일', (tester) async {
    await _open(tester);
    expect(find.text(keepAll('무슨 알람인가요?')), findsOneWidget);
    for (final t in [..._templates, '직접 입력']) {
      expect(_tile(t), findsOneWidget, reason: t);
    }
    final bar = find.byType(QuickKindBar);
    expect(
      tester
          .widget<ChoiceChip>(find.descendant(of: bar, matching: _chip('알람')))
          .selected,
      isTrue,
    );

    await _tap(tester, _tile('기상'));
    expect(_summary('시각을 골라 주세요'), findsOneWidget);
    expect(_canSave(tester), isFalse, reason: '시각은 지어내지 않는다');
    await _tap(tester, _spoken('오전 7시'));
    expect(_summary('내일 오전 7:00 · 기상'), findsOneWidget);
    expect(_enabled(tester, _chip('오늘')), isFalse, reason: '오늘 7시는 지났다');
    expect(_selected(tester, _chip('내일')), isTrue);
    await _tap(tester, _spoken('30분'));
    expect(_summary('내일 오전 7:30 · 기상'), findsOneWidget);

    await _tap(tester, _save);
    final (id, label, at) = _p.once.single;
    expect((label, at), ('기상', DateTime(2026, 10, 24, 7, 30)));
    expect(_p.repeating, isEmpty);
    expect(find.byType(QuickAlarmSheet), findsNothing);
    expect(find.text(keepAll('내일 오전 7:30 기상 알람을 맞췄어요')), findsOneWidget);
    final saved = (await _live()).single;
    expect(
      (saved.id, saved.label, saved.time, saved.date),
      (id, '기상', '07:30', '2026-10-24'),
    );

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_p.cancelled, _offIds(id));
    expect(await _live(), isEmpty);
    expect(find.text(keepAll('알람을 껐어요.')), findsOneWidget);
  });

  testWidgets('아직 오지 않은 시각은 오늘, 내일·오늘을 골라 오갈 수 있다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('출발'));
    await _tap(tester, _spoken('오후 6시'));
    await _tap(tester, _spoken('45분'));
    expect(_summary('오늘 오후 6:45 · 출발'), findsOneWidget);
    expect(_selected(tester, _chip('오늘')), isTrue);
    await _tap(tester, _chip('내일'));
    expect(_summary('내일 오후 6:45 · 출발'), findsOneWidget);
    await _tap(tester, _chip('오늘'));
    await _tap(tester, _save);
    expect(_p.once.single.$3, DateTime(2026, 10, 23, 18, 45));
    expect(find.text(keepAll('오늘 오후 6:45 출발 알람을 맞췄어요')), findsOneWidget);
  });

  testWidgets('최근에 맞춘 알람은 타일을 누르고 맞추기만 누르면 다시 맞춰진다', (tester) async {
    final store = AlarmStore();
    // 어제 아침에 울리고 끝난 기상 6:40, 꺼 둔 매일 약 9시.
    await store.add(
      SavedAlarm(
        id: 11,
        label: '기상',
        time: '06:40',
        date: '2026-10-22',
        createdAt: DateTime(2026, 10, 21, 22),
      ),
    );
    await store.add(
      SavedAlarm(
        id: 12,
        label: '약',
        time: '21:00',
        repeat: 'daily',
        createdAt: DateTime(2026, 10, 20, 8),
      ),
    );
    await store.remove(12);

    await _open(tester);
    expect(_tile('오전 6:40'), findsOneWidget, reason: '최근 타일은 시각을 함께 보인다');
    expect(_tile('오후 9:00'), findsOneWidget);
    expect(_tile('매일'), findsOneWidget, reason: '반복은 시각 아래 줄');
    // 새것부터 — 어제 맞춘 기상이 그제 맞춘 약보다 앞이다.
    expect(
      tester.getTopLeft(_tile('오전 6:40')).dx,
      lessThan(tester.getTopLeft(_tile('오후 9:00')).dx),
    );
    await _tap(tester, _tile('오전 6:40'));
    expect(_summary('내일 오전 6:40 · 기상'), findsOneWidget);
    await _tap(tester, _save);
    expect(_p.once.single.$3, DateTime(2026, 10, 24, 6, 40));

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await _tap(tester, _tile('오후 9:00'));
    expect(_summary('매일 오후 9:00 · 약'), findsOneWidget);
    expect(_selected(tester, _chip('매일')), isTrue);
    await _tap(tester, _save);
    expect(_p.repeating.single.$2, '약');
    expect(
      (_p.repeating.single.$3, _p.repeating.single.$4),
      ('21:00', 'daily'),
    );
  });

  testWidgets('아직 켜져 있는 같은 알람은 하나 더 걸지 않는다', (tester) async {
    await AlarmStore().add(
      SavedAlarm(
        id: 21,
        label: '기상',
        time: '06:30',
        repeat: 'weekdays',
        createdAt: DateTime(2026, 10, 1),
      ),
    );
    await _open(tester);
    await _tap(tester, _tile('오전 6:30'));
    await _tap(tester, _save);
    expect(_p.repeating, isEmpty);
    expect(find.byType(QuickAlarmSheet), findsNothing);
    expect(find.text(keepAll('이미 맞춰 둔 알람이에요')), findsOneWidget);
  });

  testWidgets('10분 뒤 · 30분 뒤 · 1시간 뒤는 지금부터 한 번, 최근 타일에는 남기지 않는다', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _tile('물 마시기'));
    for (final c in ['10분 뒤', '30분 뒤', '1시간 뒤']) {
      expect(_chip(c), findsOneWidget, reason: c);
    }
    await _tap(tester, _chip('1시간 뒤'));
    expect(_summary('오늘 오전 10:00 · 물 마시기'), findsOneWidget);
    // 시를 고르면 '1시간 뒤'는 꺼지고 그 시 정각이다.
    await _tap(tester, _spoken('오후 2시'));
    expect(_selected(tester, _chip('1시간 뒤')), isFalse);
    expect(_summary('오늘 오후 2:00 · 물 마시기'), findsOneWidget);
    await _tap(tester, _chip('30분 뒤'));
    expect(_summary('오늘 오전 9:30 · 물 마시기'), findsOneWidget);
    expect(_selected(tester, _chip('한 번')), isTrue);
    await _tap(tester, _save);
    expect(_p.once.single.$3, DateTime(2026, 10, 23, 9, 30));
    await tester.pump();
    expect(await AlarmStore().recent(), isEmpty, reason: '그때만 쓰는 시각');
  });

  testWidgets("요일 고르기는 여럿 고르고 '월수금'으로 맞춘다", (tester) async {
    await _open(tester);
    await _tap(tester, _tile('운동'));
    await _tap(tester, _spoken('오후 7시'));
    await _tap(tester, _chip('요일 고르기'));
    expect(_summary('요일을 골라 주세요'), findsOneWidget);
    expect(_canSave(tester), isFalse);
    for (final d in ['월', '수', '금']) {
      await _tap(tester, _day(d));
    }
    expect(_summary('매주 월·수·금 오후 7:00 · 운동'), findsOneWidget);
    expect(_chip('내일'), findsNothing, reason: '날짜 칩은 한 번일 때만');
    await _tap(tester, _save);
    final (_, label, time, repeat) = _p.repeating.single;
    expect((label, time, repeat), ('운동', '19:00', '월수금'));
    expect(parseAlarmRepeat(repeat).weekdays, [1, 3, 5]);
  });

  testWidgets('평일에서 요일 고르기로 가면 월~금에서 시작한다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('공부'));
    await _tap(tester, _spoken('오후 8시'));
    await _tap(tester, _chip('평일'));
    expect(_summary('평일 오후 8:00 · 공부'), findsOneWidget);
    await _tap(tester, _chip('요일 고르기'));
    for (final d in ['월', '화', '수', '목', '금']) {
      expect(tester.widget<FilterChip>(_day(d)).selected, isTrue, reason: d);
    }
    await _tap(tester, _day('금'));
    expect(_summary('매주 월·화·수·목 오후 8:00 · 공부'), findsOneWidget);
    await _tap(tester, _chip('매월'));
    expect(_summary('매달 23일 오후 8:00 · 공부'), findsOneWidget);
    await _tap(tester, _save);
    expect(_p.repeating.single.$4, 'monthly');
  });

  testWidgets('맞추지 못하면(알림을 못 쓰는 기기·권한 거부) 시트를 연 채 그렇다고 알린다', (tester) async {
    _p.ok = false;
    await _open(tester);
    await _tap(tester, _tile('약 먹기'));
    await _tap(tester, _spoken('오후 9시'));
    await _tap(tester, _save);
    expect(
      _text('이 기기에서는 알람을 맞출 수 없어요. 알림이 꺼져 있다면 기기 설정에서 D-AI-LY 알림을 켜 주세요.'),
      findsOneWidget,
    );
    expect(find.byType(QuickAlarmSheet), findsOneWidget);
    expect(find.text(keepAll('오늘 오후 9:00 약 먹기 알람을 맞췄어요')), findsNothing);
    expect(await _live(), isEmpty);
    // 다시 누를 수 있다.
    _p.ok = true;
    await _tap(tester, _save);
    expect(find.byType(QuickAlarmSheet), findsNothing);
  });

  testWidgets('기타는 이름 없는 알람, 직접 입력은 친 이름으로', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('기타'));
    await _tap(tester, _spoken('오전 11시'));
    expect(_summary('오늘 오전 11:00 · 알람'), findsOneWidget);
    await _tap(tester, _save);
    expect(_p.once.single.$2, '알람');
    expect(find.text(keepAll('오늘 오전 11:00 알람을 맞췄어요')), findsOneWidget);

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await _tap(tester, _tile('직접 입력'));
    await tester.enterText(find.byType(TextField), '엄마한테 전화');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('엄마한테 전화'), findsOneWidget, reason: '2단계 머리');
    await _tap(tester, _spoken('오후 12시'));
    await _tap(tester, _save);
    expect(_p.once.last.$2, '엄마한테 전화');
  });

  testWidgets('시각 고르기 — 칩에 없는 시각은 그 칩에 시각이 보인다', (tester) async {
    await _open(tester);
    await _tap(tester, _tile('기상'));
    await _tap(tester, _chip('시각 고르기'));
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '3');
    await tester.enterText(fields.last, '47');
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(_selected(tester, _chip('오전 3:47')), isTrue);
    expect(_summary('내일 오전 3:47 · 기상'), findsOneWidget);
    await _tap(tester, _save);
    expect(_p.once.single.$3, DateTime(2026, 10, 24, 3, 47));
  });

  testWidgets('고치기 — 채운 2단계에서 바꾸면 원래 알람을 끄고 새로 걸고, 되돌리면 원래대로', (tester) async {
    final old = SavedAlarm(
      id: 4242,
      label: '약',
      time: '21:00',
      repeat: 'daily',
      createdAt: DateTime(2026, 10, 1),
    );
    await AlarmStore().add(old);
    await _open(tester, edit: old);
    expect(_summary('매일 오후 9:00 · 약'), findsOneWidget);
    expect(_selected(tester, _chip('매일')), isTrue);
    expect(_selected(tester, _spoken('오후 9시')), isTrue);
    expect(find.byType(QuickKindBar), findsNothing, reason: '고치는 중에는 옮기지 않는다');
    await _tap(tester, _spoken('오후 10시'));
    await _tap(tester, _button('바꾸기'));

    final (id, label, time, repeat) = _p.repeating.single;
    expect(id, isNot(4242));
    expect((label, time, repeat), ('약', '22:00', 'daily'));
    expect(_p.cancelled, _offIds(4242));
    expect((await _live()).map((a) => a.id), [id]);
    expect(find.text(keepAll('매일 오후 10:00 약 알람을 맞췄어요')), findsOneWidget);

    _p.cancelled.clear();
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_p.cancelled, _offIds(id));
    expect(_p.repeating.last, (4242, '약', '21:00', 'daily'));
    expect((await _live()).map((a) => a.id), [4242]);
    expect(find.text(keepAll('원래 알람으로 되돌렸어요')), findsOneWidget);
  });

  testWidgets('한 번짜리를 고치면 울릴 날도 채워진다', (tester) async {
    final old = SavedAlarm(
      id: 77,
      label: '면접 전날',
      time: '20:00',
      date: '2026-10-30',
      createdAt: DateTime(2026, 10, 20),
    );
    await AlarmStore().add(old);
    await _open(tester, edit: old);
    expect(_summary('10월 30일(금) 오후 8:00 · 면접 전날'), findsOneWidget);
    expect(_selected(tester, _chip('10월 30일 (금)')), isTrue);
    await _tap(tester, _button('바꾸기'));
    expect(_p.once.single.$3, DateTime(2026, 10, 30, 20));
    expect(_p.cancelled, _offIds(77));
  });

  testWidgets('간편 입력 칩 줄로 일정에 갔다가 알람으로 돌아온다', (tester) async {
    await _open(tester);
    Finder kind(String label) =>
        find.descendant(of: find.byType(QuickKindBar), matching: _chip(label));
    await _tap(tester, kind('일정'));
    expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);
    await _tap(tester, kind('알람'));
    expect(find.text(keepAll('무슨 알람인가요?')), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget, reason: '시트는 한 번에 하나');
  });

  testWidgets('영어 — 기본 이름·칩·결과 문장', (tester) async {
    await _open(tester, locale: const Locale('en'));
    for (final t in [
      'Wake up',
      'Medicine',
      'Leave',
      'Drink water',
      'Workout',
      'Study',
      'Meeting',
      'Other',
      'Type a name',
    ]) {
      expect(_tile(t), findsOneWidget, reason: t);
    }
    await _tap(tester, _tile('Wake up'));
    for (final c in [
      'In 10 min',
      'In 1 hour',
      'Pick a time',
      'Once',
      'Daily',
      'Weekdays',
      'Weekends',
      'Pick days',
      'Monthly',
      'Today',
      'Tomorrow',
      'Pick a date',
    ]) {
      expect(_chip(c), findsOneWidget, reason: c);
    }
    await _tap(tester, _spoken('7 AM'));
    expect(_summary('tomorrow 7:00 AM · Wake up'), findsOneWidget);
    await _tap(tester, _button('Set alarm'));
    expect(
      find.text(keepAll("Alarm 'Wake up' set for tomorrow 7:00 AM")),
      findsOneWidget,
    );
  });

  group('좁은 폭·큰 글자', () {
    for (final palette in ThemePalette.values) {
      for (final dark in [false, true]) {
        final theme = dark
            ? AppTheme.dark(palette: palette)
            : AppTheme.light(palette: palette);
        testWidgets(
          '320x640·글자 200% ${palette.name} ${dark ? '다크' : '라이트'} 에서 넘치지 않고 맞추기에 닿는다',
          (tester) async {
            await AlarmStore().add(
              SavedAlarm(
                id: 31,
                label: '아침 스트레칭 알람',
                time: '06:15',
                repeat: '월수금',
                createdAt: DateTime(2026, 10, 1),
              ),
            );
            await AlarmStore().remove(31);
            await _open(
              tester,
              size: const Size(320, 640),
              textScale: 2,
              theme: theme,
            );
            expect(tester.takeException(), isNull);
            for (final c in ['지출', '수입', '일정', '알람']) {
              final r = tester.getRect(
                find.descendant(
                  of: find.byType(QuickKindBar),
                  matching: _chip(c),
                ),
              );
              expect(r.left, greaterThanOrEqualTo(0), reason: c);
              expect(r.right, lessThanOrEqualTo(320), reason: c);
            }
            await _tap(tester, _tile('직접 입력'));
            expect(tester.takeException(), isNull);
            await _tap(tester, _tile('물 마시기'));
            expect(tester.takeException(), isNull);
            await _tap(tester, _chip('1시간 뒤'));
            await _tap(tester, _spoken('오후 11시'));
            await _tap(tester, _spoken('50분'));
            await _tap(tester, _chip('요일 고르기'));
            await _tap(tester, _day('토'));
            expect(tester.takeException(), isNull);
            expect(_summary('매주 토요일 오후 11:50 · 물 마시기'), findsOneWidget);
            await tester.ensureVisible(_save);
            await tester.pumpAndSettle();
            expect(_save.hitTestable(), findsOneWidget);
            await _tap(tester, _save);
            expect(_p.repeating.single.$4, '토');
            expect(tester.takeException(), isNull);

            // 최근 타일(긴 이름·반복)도 넘치지 않는다. 큰 글자의 스낵바가 닫힌 뒤에 다시 연다.
            await tester.pump(const Duration(seconds: 7));
            await tester.pumpAndSettle();
            await tester.tap(find.text('열기'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(_tile('월·수·금'), findsOneWidget);
            await _tap(tester, _tile('오전 6:15'));
            expect(_summary('매주 월·수·금 오전 6:15 · 아침 스트레칭'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}

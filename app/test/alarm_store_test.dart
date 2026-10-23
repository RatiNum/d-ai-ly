// 입력으로 맞춘 알람 — 맞추면 목록에 남고, 끄면 걸린 예약(요일 반복 포함)을 모두 취소한다.
// 최근에 맞춘 알람은 끝나거나 꺼도 남아 간편 입력에서 다시 맞출 수 있다.
import 'dart:convert';

import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/alarms/presentation/alarms_screen.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart';
import 'package:daily_app/features/input/data/input_undo.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/alarm_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SavedAlarm _alarm(
  int id, {
  String label = '기상',
  String time = '07:00',
  String? repeat,
  String? date,
  DateTime? createdAt,
}) => SavedAlarm(
  id: id,
  label: label,
  time: time,
  repeat: repeat,
  date: date,
  createdAt: createdAt ?? DateTime(2026, 10, 14, 9),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AlarmStore', () {
    final now = DateTime(2026, 10, 14, 10);

    test('반복 알람과 아직 울리지 않은 한 번짜리만 시각 순으로 남긴다', () async {
      final store = AlarmStore();
      await store.add(_alarm(1, time: '22:00', repeat: 'daily'));
      await store.add(_alarm(2, time: '06:30', repeat: '월~금'));
      // 날짜 있는 한 번짜리: 지난 것과 남은 것.
      await store.add(_alarm(3, time: '08:00', date: '2026-10-13'));
      await store.add(_alarm(4, time: '20:00', date: '2026-10-19'));
      // 날짜 없는 한 번짜리: 맞춘 뒤 처음 오는 그 시각에 울린다.
      await store.add(_alarm(5, time: '09:30')); // 오늘 9:30 — 이미 울림
      await store.add(_alarm(6, time: '08:00')); // 내일 8:00 — 남음

      final ids = (await store.all(now: now)).map((a) => a.id);
      expect(ids, [2, 6, 4, 1]);
      // 끝난 것은 저장소에서도 정리된다.
      final again = await store.all(now: now.subtract(const Duration(days: 2)));
      expect(again.map((a) => a.id), isNot(contains(3)));
    });

    test('같은 id 는 덮어쓰고, 시각만 고치고, 지운다', () async {
      final store = AlarmStore();
      await store.add(_alarm(1, repeat: 'daily'));
      await store.add(_alarm(1, label: '약', repeat: 'daily'));
      await store.updateTime(1, '19:00');
      var list = await store.all(now: now);
      expect(list.single.label, '약');
      expect(list.single.time, '19:00');
      await store.remove(1);
      list = await store.all(now: now);
      expect(list, isEmpty);
    });

    test('알람을 끄면 요일 반복 예약까지 모두 취소하고 목록에서 뺀다', () async {
      final store = AlarmStore();
      await store.add(_alarm(42, repeat: '월,수,금'));
      final cancelled = <int>[];
      await turnOffAlarm(
        42,
        store: store,
        cancel: (id) async => cancelled.add(id),
      );
      expect(cancelled, [42, 421, 422, 423, 424, 425, 426, 427]);
      expect(await store.all(now: now), isEmpty);
    });
  });

  group('최근에 맞춘 알람', () {
    final now = DateTime(2026, 10, 14, 10);
    DateTime at(int day, [int hour = 9]) => DateTime(2026, 10, day, hour);

    test('울리고 끝났거나 끈 알람도 남고, 같은 이름·시각·반복은 새것 하나만, 새것부터 넷까지', () async {
      final store = AlarmStore();
      await store.add(_alarm(1, time: '07:00', createdAt: at(1)));
      await store.add(_alarm(2, label: '약', time: '21:00', createdAt: at(2)));
      await store.add(_alarm(3, time: '07:00', createdAt: at(3))); // 1 과 같다
      await store.add(
        _alarm(4, label: '운동', time: '19:00', repeat: '월수금', createdAt: at(4)),
      );
      await store.add(
        _alarm(
          5,
          label: '운동',
          time: '19:00',
          repeat: 'daily',
          createdAt: at(5),
        ),
      );
      await store.add(_alarm(6, label: '출발', time: '08:10', createdAt: at(6)));
      await turnOffAlarm(6, store: store, cancel: (_) async {});

      expect(await store.all(now: now), isNotEmpty, reason: '반복 알람은 남아 있다');
      final recent = await store.recent();
      expect(recent.map((a) => a.id), [6, 5, 4, 3]);
      expect((await store.recent(limit: 10)).map((a) => a.id), [6, 5, 4, 3, 2]);
    });

    test("'평일'과 '월~금'처럼 표기만 다른 반복은 같은 알람이다", () async {
      final store = AlarmStore();
      await store.add(_alarm(1, repeat: 'weekdays', createdAt: at(1)));
      await store.add(_alarm(2, repeat: '월~금', createdAt: at(2)));
      expect((await store.recent()).map((a) => a.id), [2]);
    });

    test('시각을 정정하면 최근 기록도 고친 시각이다', () async {
      final store = AlarmStore();
      await store.add(_alarm(1, time: '20:00', createdAt: at(1)));
      await store.updateTime(1, '08:00');
      expect((await store.recent()).single.time, '08:00');
    });

    test('기록이 생기기 전에 맞춘 알람은 맞춘 알람 목록에서 시작한다', () async {
      SharedPreferences.setMockInitialValues({
        AlarmStore.prefsKey: jsonEncode([
          _alarm(9, label: '기상', time: '06:30', repeat: 'weekdays').toJson(),
        ]),
      });
      final store = AlarmStore();
      expect((await store.recent()).single.id, 9);
      // 처음 쓸 때 한 번 옮겨 둔다 — 그 뒤로는 목록에서 빠져도 남는다.
      await store.add(
        _alarm(10, label: '물', time: '23:59', repeat: 'daily'),
        remember: false,
      );
      await store.remove(9);
      expect((await store.recent()).map((a) => a.id), [9]);
    });
  });

  group('맞춘 알람의 기록 경로', () {
    late WidgetRef ref;

    Future<ProviderContainer> boot(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (_, r, _) {
              ref = r;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return ProviderScope.containerOf(tester.element(find.byType(Consumer)));
    }

    testWidgets('set_alarm 은 예약에 성공한 알람만 목록에 남기고, 되돌리면 지운다', (tester) async {
      final container = await boot(tester);
      var ok = true;
      final d = FunctionDispatcher(
        ref,
        alarmDefaultLabel: '알람',
        scheduleAlarm:
            ({required id, required label, required time, repeat}) async => ok,
        scheduleAlarmOnce:
            ({required id, required label, required when}) async => ok,
        matchTemplate: (_) async => null,
      );
      await d.apply('set_alarm', {
        'label': '기상',
        'time': '06:30',
        'repeat': 'weekdays',
      });
      ok = false;
      await d.apply('set_alarm', {'label': '실패', 'time': '07:00'});
      final saved = await container.read(alarmStoreProvider).all();
      expect(saved.map((a) => (a.label, a.time, a.repeat)), [
        ('기상', '06:30', 'weekdays'),
      ]);

      final cancelled = <int>[];
      await undoApplied(
        container,
        d.applied,
        cancelNotification: (id) async => cancelled.add(id),
      );
      expect(cancelled.first, d.applied.single.id);
      expect(await container.read(alarmStoreProvider).all(), isEmpty);
    });
  });

  testWidgets('설정 > 맞춘 알람에서 알람을 보고 끈다', (tester) async {
    final store = AlarmStore();
    await store.add(
      _alarm(
        7,
        label: '기상',
        time: '06:30',
        repeat: 'weekdays',
        createdAt: DateTime.now(),
      ),
    );
    final cancelled = <int>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          alarmStoreProvider.overrideWithValue(_CancelSpy(cancelled)),
        ],
        child: const MaterialApp(
          locale: Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AlarmsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('기상'), findsOneWidget);
    expect(find.text(keepAll('평일 오전 6:30')), findsOneWidget);

    await tester.tap(find.byTooltip('알람 끄기'));
    await tester.pumpAndSettle();
    expect(find.text('기상'), findsNothing);
    expect(find.text(keepAll('알람을 껐어요.')), findsOneWidget);
  });
}

/// 화면이 끈 알람을 기록한다(알림 취소 자체는 위 단위 테스트가 본다 — 테스트에서는
/// 알림 플러그인을 건드리지 않아 취소가 아무것도 하지 않는다).
class _CancelSpy extends AlarmStore {
  _CancelSpy(this.removed);

  final List<int> removed;

  @override
  Future<void> remove(int id) {
    removed.add(id);
    return super.remove(id);
  }
}

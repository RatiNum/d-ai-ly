// 지금 시각에 따라 바뀌는 값 — 앱을 켜 둔 채 자정·07:00·19:00 을 넘기거나 다시 앞으로
// 오면 '오늘' 기준 프로바이더와 시간 자동 테마가 다시 계산된다.
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calendar extends CalendarRepository {
  final dates = <String>[];

  @override
  Future<List<Map<String, dynamic>>> getEventsByDate(String date) async {
    dates.add(date);
    return const [];
  }
}

void main() {
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 10, 14, 23, 59, 50);
    appClock = () => now;
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('자정을 넘기면 오늘이 바뀌고 오늘 일정을 다시 읽는다', (tester) async {
    final calendar = _Calendar();
    final container = ProviderContainer(
      overrides: [calendarRepositoryProvider.overrideWithValue(calendar)],
    );
    container.listen(todayEventsProvider, (_, _) {});
    await tester.pump();
    expect(calendar.dates, ['2026-10-14']);

    now = DateTime(2026, 10, 15, 0, 0, 2);
    await tester.pump(const Duration(seconds: 12));
    await tester.pump();
    expect(container.read(currentDayProvider), DateTime(2026, 10, 15));
    expect(calendar.dates, ['2026-10-14', '2026-10-15']);
    container.dispose();
  });

  testWidgets('잠든 사이 날이 바뀌었으면 복귀 때 맞추고, 같은 날이면 다시 그리지 않는다', (tester) async {
    now = DateTime(2026, 10, 14, 10);
    final container = ProviderContainer();
    var notified = 0;
    container.listen(currentDayProvider, (_, _) => notified++);

    now = DateTime(2026, 10, 14, 15);
    container.read(currentDayProvider.notifier).refresh();
    expect(notified, 0);

    now = DateTime(2026, 10, 17, 8);
    container.read(currentDayProvider.notifier).refresh();
    expect(notified, 1);
    expect(container.read(currentDayProvider), DateTime(2026, 10, 17));
    container.dispose();
  });

  testWidgets('시간 자동 테마는 19시에 어두워지고 7시에 밝아진다', (tester) async {
    now = DateTime(2026, 10, 14, 18, 59, 58);
    final container = ProviderContainer();
    ThemeMode mode() => resolveThemeMode(
      ThemeChoice.auto,
      night: container.read(isNightProvider),
    );
    container.listen(isNightProvider, (_, _) {});
    expect(mode(), ThemeMode.light);

    now = DateTime(2026, 10, 14, 19, 0, 1);
    await tester.pump(const Duration(seconds: 4));
    expect(mode(), ThemeMode.dark);

    // 밤새 잠들었다가 아침에 복귀.
    now = DateTime(2026, 10, 15, 7, 30);
    container.read(isNightProvider.notifier).refresh();
    expect(mode(), ThemeMode.light);
    container.dispose();
  });

  test('밤/낮 경계', () {
    expect(isNightAt(DateTime(2026, 10, 14, 6, 59)), isTrue);
    expect(isNightAt(DateTime(2026, 10, 14, 7)), isFalse);
    expect(isNightAt(DateTime(2026, 10, 14, 18, 59)), isFalse);
    expect(isNightAt(DateTime(2026, 10, 14, 19)), isTrue);
    expect(resolveThemeMode(ThemeChoice.dark, night: false), ThemeMode.dark);
  });
}

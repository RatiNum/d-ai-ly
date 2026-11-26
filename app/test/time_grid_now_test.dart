// 시간표는 처음 열 때 지금 시각 조금 앞부터 보인다(2026-11-26). 예전에는 늘 7:30 부터였다.
import 'package:daily_app/features/calendar/widgets/time_grid.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _hh = TimeGrid.hourHeight;

Widget _grid(DateTime now) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('ko'),
  home: Scaffold(
    body: SizedBox(
      height: 600,
      child: TimeGrid(
        days: [for (var i = 23; i <= 29; i++) DateTime(2026, 11, i)],
        events: const [],
        onTapEvent: (_) {},
        onSelectDay: (_) {},
        onPrev: () {},
        onNext: () {},
        now: now,
      ),
    ),
  ),
);

double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).last).position.pixels;

void main() {
  test('맨 위는 지금보다 1시간 반 앞', () {
    expect(
      TimeGrid.initialOffset(DateTime(2026, 11, 26, 17), maxOffset: 9999),
      15.5 * _hh,
    );
    expect(
      TimeGrid.initialOffset(DateTime(2026, 11, 26, 9, 30), maxOffset: 9999),
      8 * _hh,
    );
  });

  test('이른 새벽은 0시, 밤늦게는 격자 끝에서 멈춘다', () {
    expect(
      TimeGrid.initialOffset(DateTime(2026, 11, 26, 0, 40), maxOffset: 900),
      0,
    );
    expect(
      TimeGrid.initialOffset(DateTime(2026, 11, 26, 23, 50), maxOffset: 900),
      900,
    );
    // 격자가 화면보다 짧으면 움직이지 않는다.
    expect(
      TimeGrid.initialOffset(DateTime(2026, 11, 26, 17), maxOffset: -10),
      0,
    );
  });

  testWidgets('14시에 열면 12:30 이 맨 위고 13시 눈금이 보인다', (tester) async {
    await tester.pumpWidget(_grid(DateTime(2026, 11, 26, 14)));
    await tester.pumpAndSettle();
    expect(_offset(tester), 12.5 * _hh);
    final viewport = tester.getRect(find.byType(Scrollable).last);
    expect(viewport.contains(tester.getRect(find.text('13')).center), isTrue);
    expect(viewport.contains(tester.getRect(find.text('8')).center), isFalse);
  });

  testWidgets('저녁(17시)에는 격자 끝까지 내려 밤 시간이 다 보인다', (tester) async {
    await tester.pumpWidget(_grid(DateTime(2026, 11, 26, 17)));
    await tester.pumpAndSettle();
    final pos = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;
    // 15:30 을 맨 위에 두면 아래가 비므로 끝에서 멈춘다 — 그래도 16시는 보인다.
    expect(pos.pixels, pos.maxScrollExtent);
    expect(pos.pixels, lessThanOrEqualTo(15.5 * _hh));
    final viewport = tester.getRect(find.byType(Scrollable).last);
    expect(viewport.contains(tester.getRect(find.text('16')).center), isTrue);
  });
}

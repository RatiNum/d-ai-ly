// 설정 > 맞춘 알람 — '+'는 알람 간편 입력, 줄을 누르면 고치기(원래 알람을 끄고 새로), 왼쪽으로
// 밀면 끄기와 되돌리기(같은 알람을 다시 건다), 길게 누르면 동작 시트, 끄기 버튼, 좁은 폭·큰 글자.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/alarms/data/alarm_scheduler.dart';
import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/alarms/presentation/alarms_screen.dart';
import 'package:daily_app/features/alarms/widgets/quick_alarm_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/alarm_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Platform {
  bool ok = true;
  final repeating = <(int, String, String, String?)>[];
  final cancelled = <int>[];

  AlarmPlatform get platform => AlarmPlatform(
    schedule: ({required id, required label, required time, repeat}) async {
      repeating.add((id, label, time, repeat));
      return ok;
    },
    scheduleOnce: ({required id, required label, required when}) async => ok,
    cancel: (id) async => cancelled.add(id),
  );
}

late _Platform _p;

List<int> _offIds(int id) => [id, for (var d = 1; d <= 7; d++) id * 10 + d];

/// 반복 알람 둘 — 끝나지 않아 목록에 남는다.
Future<void> _seed({String wakeLabel = '기상'}) async {
  final store = AlarmStore();
  await store.add(
    SavedAlarm(
      id: 7,
      label: wakeLabel,
      time: '06:30',
      repeat: 'weekdays',
      createdAt: DateTime.now(),
    ),
  );
  await store.add(
    SavedAlarm(
      id: 8,
      label: '약',
      time: '21:00',
      repeat: 'daily',
      createdAt: DateTime.now(),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(400, 800),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [alarmPlatformProvider.overrideWithValue(_p.platform)],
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
        home: const AlarmsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _text(String text) => find.byWidgetPredicate(
  (w) =>
      w is Text &&
      w.data?.replaceAll('\u2060', '').replaceAll('\u00A0', ' ') == text,
);

Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListTile));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _p = _Platform();
  });

  testWidgets("'+' 는 알람 간편 입력을 연다", (tester) async {
    await _pump(tester);
    expect(find.text(keepAll('맞춰 둔 알람이 없어요')), findsOneWidget);
    await tester.tap(find.byTooltip('알람 맞추기'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickAlarmSheet), findsOneWidget);
    expect(find.text(keepAll('무슨 알람인가요?')), findsOneWidget);
  });

  testWidgets('줄을 누르면 채운 간편 입력으로 고치고, 바꾸면 원래 알람을 끄고 새로 건다', (tester) async {
    await _seed();
    await _pump(tester);
    await tester.tap(_row('약'));
    await tester.pumpAndSettle();
    expect(_text('매일 오후 9:00 · 약'), findsOneWidget);
    final tenPm = find.ancestor(
      of: find.byWidgetPredicate(
        (w) => w is Text && w.semanticsLabel == '오후 10시',
      ),
      matching: find.byType(ChoiceChip),
    );
    await tester.ensureVisible(tenPm);
    await tester.tap(tenPm);
    await tester.pumpAndSettle();
    final change = find.widgetWithText(FilledButton, keepAll('바꾸기'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();

    expect(_p.cancelled, _offIds(8));
    expect(_p.repeating.single.$3, '22:00');
    expect(find.byType(QuickAlarmSheet), findsNothing);
    expect(find.text(keepAll('매일 오후 10:00')), findsOneWidget);
    expect(find.text(keepAll('매일 오후 9:00')), findsNothing);
  });

  testWidgets('왼쪽으로 밀면 끄고, 되돌리면 같은 알람을 다시 건다', (tester) async {
    await _seed();
    await _pump(tester);
    await tester.drag(_row('기상'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('기상'), findsNothing);
    expect(_p.cancelled, _offIds(7));
    expect(find.text(keepAll('알람을 껐어요.')), findsOneWidget);
    expect((await AlarmStore().all()).map((a) => a.id), [8]);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_p.repeating.single, (7, '기상', '06:30', 'weekdays'));
    expect(find.text('기상'), findsOneWidget);
    expect(find.text(keepAll('평일 오전 6:30')), findsOneWidget);
    expect(find.text(keepAll('알람을 다시 맞췄어요')), findsOneWidget);
  });

  testWidgets('오른쪽으로 밀면 아무 일도 없다(끄기는 왼쪽)', (tester) async {
    await _seed();
    await _pump(tester);
    await tester.drag(_row('기상'), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('기상'), findsOneWidget);
    expect(_p.cancelled, isEmpty);
  });

  testWidgets('끄기 버튼도 되돌리기를 단다, 다시 걸지 못하면 그렇다고 알린다', (tester) async {
    await _seed();
    await _pump(tester);
    await tester.tap(
      find.descendant(of: _row('약'), matching: find.byTooltip('알람 끄기')),
    );
    await tester.pumpAndSettle();
    expect(find.text('약'), findsNothing);
    expect(_p.cancelled, _offIds(8));
    _p.ok = false;
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        keepAll('이 기기에서는 알람을 맞출 수 없어요. 알림이 꺼져 있다면 기기 설정에서 D-AI-LY 알림을 켜 주세요.'),
      ),
      findsOneWidget,
    );
    expect(find.text('약'), findsNothing);
  });

  testWidgets('길게 누르면 고치기 · 끄기 시트', (tester) async {
    await _seed();
    await _pump(tester);
    await tester.longPress(_row('약'));
    await tester.pumpAndSettle();
    expect(find.text('수정'), findsOneWidget);
    await tester.tap(find.text('알람 끄기'));
    await tester.pumpAndSettle();
    expect(find.text('약'), findsNothing);
    expect(_p.cancelled, _offIds(8));

    await tester.longPress(_row('기상'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('수정'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickAlarmSheet), findsOneWidget);
    expect(_text('평일 오전 6:30 · 기상'), findsOneWidget);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      final theme = dark
          ? AppTheme.dark(palette: palette)
          : AppTheme.light(palette: palette);
      testWidgets(
        '320x640·글자 200% ${palette.name} ${dark ? '다크' : '라이트'} 에서 넘치지 않고 끄기 버튼이 가리지 않는다',
        (tester) async {
          await _seed(wakeLabel: '아침 스트레칭과 물 한 잔');
          await _pump(
            tester,
            size: const Size(320, 640),
            textScale: 2,
            theme: theme,
          );
          expect(tester.takeException(), isNull);
          final off = find.byTooltip('알람 끄기');
          expect(off, findsNWidgets(2));
          await tester.scrollUntilVisible(off.last, 100);
          await tester.pumpAndSettle();
          expect(
            off.last.hitTestable(),
            findsOneWidget,
            reason: '+ 버튼에 가리지 않는다',
          );
          expect(find.byTooltip('알람 맞추기').hitTestable(), findsOneWidget);
          await tester.drag(_row('약'), const Offset(-500, 0));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('약'), findsNothing);
        },
      );
    }
  }
}

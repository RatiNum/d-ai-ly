// 고치거나 지울 기록이 여럿일 때 고르는 시트 — 누르면 그 순번, 취소면 null(아무것도 바꾸지
// 않는다). 320dp·글자 2배·라이트/다크·두 팔레트에서 넘치지 않는다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart';
import 'package:daily_app/features/input/widgets/target_choice_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 시트는 줄바꿈을 낱말 단위로 하려고 글자를 [keepAll] 로 바꿔 그린다.
Finder _text(String s) => find.text(keepAll(s));

void main() {
  final now = DateTime(2026, 11, 9, 10);
  const question = TargetQuestion(
    kind: 'calendar',
    delete: false,
    choices: [
      AppliedRecord(
        kind: 'calendar',
        id: 1,
        title: '팀 회의',
        date: '2026-11-10',
        time: '10:00',
      ),
      AppliedRecord(
        kind: 'calendar',
        id: 2,
        title: '팀 회의 준비 자료 정리와 발표 연습',
        date: '2026-11-10',
        time: '15:00',
      ),
    ],
  );

  Future<Future<int?>> open(
    WidgetTester tester, {
    TargetQuestion q = question,
    Size size = const Size(400, 800),
    double textScale = 1,
    ThemeData? theme,
    Locale locale = const Locale('ko'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold();
          },
        ),
      ),
    );
    final result = showTargetChoiceSheet(ctx, q, now: now);
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('후보를 결과 줄과 같은 표기로 보여 주고, 누른 줄의 순번을 돌려준다', (tester) async {
    final result = await open(tester);
    expect(_text('어느 일정을 바꿀까요?'), findsOneWidget);
    expect(_text('내일 오전 10:00 팀 회의'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('target-choice-1')));
    await tester.pumpAndSettle();
    expect(await result, 1);
  });

  testWidgets('취소를 누르거나 밖을 누르면 null — 아무것도 바꾸지 않는다', (tester) async {
    var result = await open(tester);
    await tester.tap(find.byKey(const ValueKey('target-choice-cancel')));
    await tester.pumpAndSettle();
    expect(await result, isNull);

    result = await open(tester);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });

  testWidgets('지우기·알람은 묻는 말과 표기가 다르다, 영어 화면도', (tester) async {
    const alarms = TargetQuestion(
      kind: 'alarm',
      delete: true,
      choices: [
        AppliedRecord(kind: 'alarm', id: 7, title: '기상', time: '07:00'),
        AppliedRecord(kind: 'alarm', id: 8, time: '19:00'),
      ],
    );
    var result = await open(tester, q: alarms);
    expect(_text('어느 알람을 지울까요?'), findsOneWidget);
    expect(_text('오전 7:00 기상'), findsOneWidget);
    expect(_text('오후 7:00'), findsOneWidget);
    await tester.tap(_text('오전 7:00 기상'));
    await tester.pumpAndSettle();
    expect(await result, 0);

    result = await open(tester, q: alarms, locale: const Locale('en'));
    expect(_text('Which alarm should I delete?'), findsOneWidget);
    expect(_text('7:00 AM 기상'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('target-choice-cancel')));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });

  for (final (palette, dark) in [
    (ThemePalette.classic, false),
    (ThemePalette.classic, true),
    (ThemePalette.coralMocha, false),
    (ThemePalette.coralMocha, true),
  ]) {
    final tag = '${palette.name}${dark ? ' 다크' : ''}';
    testWidgets('320dp·글자 2배에서도 넘치지 않고 후보 여섯 개를 스크롤해 고른다 — $tag', (
      tester,
    ) async {
      final many = TargetQuestion(
        kind: 'expense',
        delete: false,
        choices: [
          for (var i = 0; i < 6; i++)
            AppliedRecord(
              kind: 'expense',
              id: i,
              title: '김밥천국 점심 $i',
              date: '2026-11-0${i + 1}',
              amount: 9000,
            ),
        ],
      );
      final result = await open(
        tester,
        q: many,
        size: const Size(320, 640),
        textScale: 2,
        theme: dark
            ? AppTheme.dark(palette: palette)
            : AppTheme.light(palette: palette),
      );
      expect(tester.takeException(), isNull);
      final last = find.byKey(const ValueKey('target-choice-5'));
      await tester.scrollUntilVisible(
        last,
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(last).right, lessThanOrEqualTo(320));
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(await result, 5);
    });
  }
}

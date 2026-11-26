// 머리줄 '메뉴' — 아이콘만 있던 기능을 이름·설명과 함께 한 시트에 모은다(2026-11-26).
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/features/menu/widgets/app_menu.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(
  Widget leading, {
  double textScale = 1,
  Locale locale = const Locale('ko'),
}) => ProviderScope(
  overrides: [weeklyReportsProvider.overrideWith((ref) async => [])],
  child: MaterialApp(
    theme: AppTheme.light(),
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
      appBar: AppBar(
        leadingWidth: AppMenuButton.leadingWidth,
        leading: leading,
        title: const Text('목표'),
        actions: [IconButton(icon: const Icon(Icons.add), onPressed: () {})],
      ),
    ),
  ),
);

void main() {
  testWidgets('글자가 붙은 메뉴 버튼이 시트를 열고, 줄마다 이름과 설명이 있다', (tester) async {
    await tester.pumpWidget(_app(const AppMenuButton()));
    expect(find.widgetWithText(OutlinedButton, '메뉴'), findsOneWidget);

    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    expect(find.text('기록하고 돌아보기'), findsOneWidget);
    for (final (label, desc) in [
      ('하루 한 줄 일기', '오늘 하루를 한 줄로 남기고 기분을 골라요'),
      ('주간 회고', '지난 한 주의 일정·지출·목표를 정리해 보여 줘요'),
    ]) {
      expect(find.text(keepAll(label)), findsOneWidget, reason: label);
      expect(find.text(keepAll(desc)), findsOneWidget, reason: desc);
    }
    // 대화 읽기는 입력바가 한다(붙여 넣어 보내기·사진 버튼) — 메뉴에 따로 두지 않는다.
    expect(find.byKey(const Key('menu-chat')), findsNothing);
  });

  testWidgets('탭 기능은 위 칸에 오고, 고르면 시트가 닫힌 뒤 실행된다', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      _app(
        AppMenuButton(
          title: '목표',
          items: [
            AppMenuItem(
              id: 'archive',
              icon: Icons.inventory_2_outlined,
              label: '완료·포기한 목표',
              description: '다 이뤘거나 그만둔 목표를 다시 봐요',
              onSelected: () => opened++,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    // 탭 칸이 공통 칸보다 위에 있다.
    final tabRow = tester.getTopLeft(find.byKey(const Key('menu-archive')));
    final commonRow = tester.getTopLeft(find.byKey(const Key('menu-diary')));
    expect(tabRow.dy, lessThan(commonRow.dy));

    await tester.tap(find.byKey(const Key('menu-archive')));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.byType(AppMenuSheet), findsNothing);
  });

  testWidgets('주간 회고를 고르면 회고 화면이 열린다', (tester) async {
    await tester.pumpWidget(_app(const AppMenuButton()));
    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-report')));
    await tester.pumpAndSettle();
    expect(find.byType(WeeklyReportScreen), findsOneWidget);
  });

  for (final (name, width, scale) in [
    ('320dp·글자 200%', 320.0, 2.0),
    ('360dp', 360.0, 1.0),
  ]) {
    testWidgets('좁은 화면에서도 머리줄과 시트가 넘치지 않는다: $name', (tester) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const AppMenuButton(), textScale: scale));
      expect(tester.takeException(), isNull);
      // 버튼은 leading 칸 안에 들어간다.
      final box = tester.getRect(find.byKey(AppMenuButton.buttonKey));
      expect(box.right, lessThanOrEqualTo(AppMenuButton.leadingWidth));

      await tester.tap(find.byKey(AppMenuButton.buttonKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 큰 글자에서는 시트가 길어져 끌어 올려 마지막 줄까지 닿는다.
      await tester.dragUntilVisible(
        find.byKey(const Key('menu-report')),
        find.byType(AppMenuSheet),
        const Offset(0, -120),
      );
      expect(find.byKey(const Key('menu-report')), findsOneWidget);
    });
  }

  testWidgets('영어에서도 글자가 붙는다', (tester) async {
    await tester.pumpWidget(
      _app(const AppMenuButton(), locale: const Locale('en')),
    );
    expect(find.widgetWithText(OutlinedButton, 'Menu'), findsOneWidget);
    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    expect(find.text('Record and look back'), findsOneWidget);
  });
}

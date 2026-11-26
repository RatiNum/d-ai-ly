// 사용 설명서(11-26) — 웹 사용자 테스트의 첫 화면이자 메뉴 > 사용 설명서.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/features/menu/widgets/app_menu.dart';
import 'package:daily_app/features/onboarding/presentation/usage_guide_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home, {double textScale = 1}) => ProviderScope(
  overrides: [weeklyReportsProvider.overrideWith((ref) async => [])],
  child: MaterialApp(
    theme: AppTheme.light(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('ko'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  ),
);

void main() {
  testWidgets('여섯 쪽을 [다음]으로 넘기고 마지막 쪽의 [닫기]로 닫는다', (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => UsageGuideScreen.show(context),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('D-AI-LY 사용 설명서')), findsOneWidget);
    for (final title in [
      '아래 입력창에 한 문장',
      '누르기만으로 넣기',
      '사진과 대화',
      '네 개의 탭',
      '메뉴와 고치기',
    ]) {
      await tester.tap(find.widgetWithText(FilledButton, '다음'));
      await tester.pumpAndSettle();
      expect(find.text(keepAll(title)), findsOneWidget, reason: title);
    }
    expect(find.widgetWithText(FilledButton, '다음'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, '닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(UsageGuideScreen), findsNothing);
  });

  testWidgets('사진 쪽은 사진이 서버로 가지 않는다고 알린다', (tester) async {
    await tester.pumpWidget(_app(const UsageGuideScreen()));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.widgetWithText(FilledButton, '다음'));
      await tester.pumpAndSettle();
    }
    expect(find.text(keepAll('사진은 밖으로 안 나가요')), findsOneWidget);
    expect(find.text(keepAll('대화 붙여넣기')), findsOneWidget);
  });

  testWidgets('320dp·글자 200% 에서도 넘치지 않는다(쪽 안에서 내려 읽는다)', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const UsageGuideScreen(), textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.widgetWithText(FilledButton, '다음'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('메뉴에서 사용 설명서를 다시 연다', (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          appBar: AppBar(
            leadingWidth: AppMenuButton.leadingWidth,
            leading: const AppMenuButton(),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-guide')));
    await tester.pumpAndSettle();
    expect(find.byType(UsageGuideScreen), findsOneWidget);
  });
}

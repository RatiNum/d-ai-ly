import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/shared/app_snack.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 공용 스낵바 규칙: 버튼이 있으면 저절로 닫히고(10-06 리허설 결함 3), 스크린리더
/// 사용자에게는 닫지 않고 닫기 아이콘을 단다. 오류는 테마의 error 색이다.
void main() {
  Future<ScaffoldMessengerState> pump(
    WidgetTester tester, {
    bool screenReader = false,
  }) async {
    // 스크린리더 여부는 앱 맨 위 MediaQuery(플랫폼 값)에서 온다 — 메신저가 그 아래에 있다.
    if (screenReader) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: SizedBox.expand()),
      ),
    );
    return tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger));
  }

  testWidgets('버튼이 있어도 6초 뒤 닫힌다', (tester) async {
    final m = await pump(tester);
    showAppSnack(m, '저장했어요', actionLabel: '되돌리기', onAction: () {});
    await tester.pumpAndSettle();
    expect(find.text('되돌리기'), findsOneWidget);
    // 버튼을 누를 시간(6초)은 남아 있어야 하고, 그 뒤에는 닫혀야 한다.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text(keepAll('저장했어요')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('저장했어요')), findsNothing);
  });

  testWidgets('근거 보기 링크가 붙으면 12초 떠 있다(11-12 리허설)', (tester) async {
    final m = await pump(tester);
    showAppSnack(
      m,
      '저장했어요',
      actionLabel: '되돌리기',
      onAction: () {},
      detailsLabel: '근거 보기',
      onDetails: () {},
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('근거 보기'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('근거 보기'), findsNothing);
  });

  testWidgets('스크린리더가 켜져 있으면 버튼 스낵바를 닫지 않고 닫기 아이콘을 단다', (tester) async {
    final m = await pump(tester, screenReader: true);
    showAppSnack(m, '저장했어요', actionLabel: '되돌리기', onAction: () {});
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('저장했어요')), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('오류는 colorScheme.error 배경, 안내는 테마 기본색', (tester) async {
    final m = await pump(tester);
    showAppSnack(m, '실패했어요', tone: SnackTone.error);
    await tester.pumpAndSettle();
    final scheme = AppTheme.light().colorScheme;
    final error = scheme.error;
    // 글자도 onError — 기본(onInverseSurface)이면 대비가 우연에 맡겨진다.
    expect(
      tester.widget<Text>(find.text(keepAll('실패했어요'))).style?.color,
      scheme.onError,
    );
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
      error,
    );

    showAppSnack(m, '안내', replace: true);
    await tester.pumpAndSettle();
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
      isNull,
    );
    // 테마가 floating 이라 독(bottomNavigationBar) 위에 뜬다.
    final theme = AppTheme.light().snackBarTheme;
    expect(theme.behavior, SnackBarBehavior.floating);
  });

  testWidgets('replace 는 떠 있던 것을 걷고 바로 띄운다', (tester) async {
    final m = await pump(tester);
    showAppSnack(m, '첫째');
    await tester.pumpAndSettle();
    showAppSnack(m, '둘째', replace: true);
    await tester.pumpAndSettle();
    expect(find.text(keepAll('첫째')), findsNothing);
    expect(find.text(keepAll('둘째')), findsOneWidget);
  });
}

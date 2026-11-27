import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/home/presentation/home_screen.dart';
import 'package:daily_app/features/menu/widgets/app_menu.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 머리줄 제목이 화면 한가운데에 서는지(11-27 '홈의 D-AI-LY 와 가계부 제목이 치우쳐 있다').
/// 360(갤럭시)·390(아이폰)·430(시연 칸) 폭에서 잰다.

class _NoHistory extends ExpensesRepository {
  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => const [];
}

Widget _app(Widget home) => ProviderScope(
  overrides: [
    expensesRepositoryProvider.overrideWithValue(_NoHistory()),
    expensesProvider.overrideWith((ref, m) async => []),
    incomesProvider.overrideWith((ref, m) async => []),
    budgetsProvider.overrideWith((ref) async => []),
  ],
  child: MaterialApp(
    // 실제 앱 테마 — 머리줄 제목 가운데 정렬(centerTitle)을 테마가 정한다.
    theme: AppTheme.light(),
    locale: const Locale('ko'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

void _size(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in const [360.0, 390.0, 430.0]) {
    testWidgets('홈: D-AI-LY 글자가 가운데이고 메뉴·아이콘과 겹치지 않는다 ($width)', (
      tester,
    ) async {
      _size(tester, width);
      await tester.pumpWidget(
        _app(
          Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              titleSpacing: 0,
              title: const HomeHeader(unread: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final word = tester.getRect(find.text('D-AI-LY'));
      expect(word.center.dx, moreOrLessEquals(width / 2, epsilon: 0.5));
      final menu = tester.getRect(find.byKey(AppMenuButton.buttonKey));
      final brand = tester.getRect(find.byKey(const Key('home-brand')));
      // 마크(브랜드 묶음의 왼쪽 끝)가 메뉴 버튼 오른쪽에 있다.
      expect(brand.left, greaterThan(menu.right));
      final bell = tester.getRect(find.byIcon(Icons.notifications_none));
      expect(word.right, lessThan(bell.left));
      // 메뉴 버튼은 다른 탭(AppBar.leading)과 같은 자리다.
      expect(menu.left, moreOrLessEquals(8, epsilon: 0.5));
    });

    testWidgets('가계부: 제목과 달 이동이 가운데에 선다 ($width)', (tester) async {
      _size(tester, width);
      await tester.pumpWidget(_app(const ExpensesScreen()));
      await tester.pumpAndSettle();
      final title = tester.getRect(
        find.descendant(of: find.byType(AppBar), matching: find.text('가계부')),
      );
      expect(title.center.dx, moreOrLessEquals(width / 2, epsilon: 0.5));
      final month = tester.getRect(find.byKey(const Key('expenses-month')));
      expect(month.center.dx, moreOrLessEquals(width / 2, epsilon: 0.5));
      expect(find.byTooltip('이전 달'), findsOneWidget);
      expect(find.byTooltip('다음 달'), findsOneWidget);
    });
  }

  testWidgets('가계부: 지난 달로 갔다가 이번 달로 돌아오고, 이번 달에서는 다음 달이 막힌다', (tester) async {
    _size(tester, 390);
    await tester.pumpWidget(_app(const ExpensesScreen()));
    await tester.pumpAndSettle();
    String shown() =>
        tester.widget<Text>(find.byKey(const Key('expenses-month'))).data!;
    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1, 1);
    expect(shown(), '${now.year}년 ${now.month}월');
    IconButton next() => tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.chevron_right),
        matching: find.byType(IconButton),
      ),
    );
    expect(next().onPressed, isNull);
    await tester.tap(find.byTooltip('이전 달'));
    await tester.pumpAndSettle();
    expect(shown(), '${prev.year}년 ${prev.month}월');
    expect(ym(prev), isNot(ym(now)));
    expect(next().onPressed, isNotNull);
    await tester.tap(find.byTooltip('다음 달'));
    await tester.pumpAndSettle();
    expect(shown(), '${now.year}년 ${now.month}월');
  });
}

// 가계부 내역 위 '자주 쓰는 기록' 타일 — 첫 날짜 머리 위에 뜨고, 누르면 오늘 날짜로 기록
// (되돌리기), 길게 누르면 숨기기, 내역 필터를 따르고, 지난달 조회·빈 목록에서는 안 보인다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _today = DateTime.now();
final _todayYmd = ymd(_today);
final _month = ym(_today);

Map<String, Object?> _h(String? category, String? note, int amount, int ago) {
  final d = ymd(DateTime(_today.year, _today.month, _today.day - ago));
  return {
    'category': category,
    'note': note,
    'amount': amount,
    'date': d,
    'created_at': '${d}T09:00:00',
  };
}

class _Money extends ExpensesRepository {
  _Money({this.history = true});

  final bool history;
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];
  final deletedExpenses = <int>[];
  final deletedIncomes = <int>[];

  @override
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async {
    expenses.add({
      'amount': amount,
      'category': category,
      'merchant': merchant,
      'memo': memo,
      'date': date,
    });
    return 100 + expenses.length;
  }

  @override
  Future<int> insertIncome({
    required double amount,
    String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) async {
    incomes.add({
      'amount': amount,
      'category': category,
      'memo': memo,
      'date': date,
    });
    return 200 + incomes.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deletedExpenses.add(id);

  @override
  Future<void> deleteIncome(int id) async => deletedIncomes.add(id);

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
  }) async {
    if (!history) return const [];
    return income
        ? [_h('월급', null, 3000000, 40), _h('월급', null, 3000000, 10)]
        : [
            _h('카페', '스타벅스', 4500, 1),
            _h('카페', '스타벅스', 4500, 3),
            _h('카페', '스타벅스', 4500, 9),
            _h('식비', '점심', 9000, 2),
            _h('식비', '점심', 9000, 5),
            _h('쇼핑', '무신사', 59000, 4),
          ];
  }
}

class _Saving extends SavingService {
  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async => null;

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => null;
}

late _Money _money;

Future<void> _pump(
  WidgetTester tester, {
  bool history = true,
  ThemeData? theme,
}) async {
  _money = _Money(history: history);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        savingServiceProvider.overrideWithValue(_Saving()),
        expensesProvider.overrideWith(
          (ref, m) async => m == _month
              ? [
                  {
                    'id': 7,
                    'date': _todayYmd,
                    'amount': 3000,
                    'category': '편의점',
                    'merchant': 'GS25',
                    'created_at': '$_todayYmd 09:00:00',
                  },
                ]
              : <Map<String, dynamic>>[],
        ),
        incomesProvider.overrideWith((ref, m) async => []),
        budgetsProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        theme: theme,
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ExpensesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _menuItem(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.widgetWithText(ListTile, label),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('첫 날짜 머리 위에 자주 쓰는 묶음이 많이 쓴 순으로 뜬다(한 번뿐인 것은 빼고)', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester);
    expect(find.text('자주 쓰는 기록'), findsOneWidget);
    expect(find.text('스타벅스'), findsOneWidget);
    expect(find.text('점심'), findsOneWidget);
    expect(find.text('월급'), findsOneWidget);
    expect(find.text('무신사'), findsNothing);
    expect(
      tester.getTopLeft(find.text('스타벅스')).dx,
      lessThan(tester.getTopLeft(find.text('월급')).dx),
      reason: '세 번 쓴 스타벅스가 앞',
    );
    expect(
      tester.getTopLeft(find.text('자주 쓰는 기록')).dy,
      lessThan(tester.getTopLeft(find.text('오늘')).dy),
      reason: '첫 날짜 머리 위',
    );
    expect(
      tester.getTopLeft(find.text('전체 내역')).dy,
      lessThan(tester.getTopLeft(find.text('자주 쓰는 기록')).dy),
    );
  });

  testWidgets('타일을 누르면 오늘 날짜로 기록하고, 되돌리면 지운다', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester);
    await tester.tap(find.text('스타벅스'));
    await tester.pumpAndSettle();
    expect(_money.expenses, [
      {
        'amount': 4500.0,
        'category': '카페',
        'merchant': '스타벅스',
        'memo': null,
        'date': _todayYmd,
      },
    ]);
    expect(find.text(keepAll('스타벅스 4,500원을 기록했어요')), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.deletedExpenses, [101]);

    await tester.tap(find.text('월급'));
    await tester.pumpAndSettle();
    expect(_money.incomes.single['date'], _todayYmd);
    expect(find.text(keepAll('월급 3,000,000원을 기록했어요')), findsOneWidget);
  });

  testWidgets('길게 누르면 숨기기 — 타일이 빠지고 설정에 남는다', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester);
    await tester.longPress(find.text('점심'));
    await tester.pumpAndSettle();
    await tester.tap(_menuItem('숨기기'));
    await tester.pumpAndSettle();
    expect(find.text('점심'), findsNothing);
    expect(find.text('스타벅스'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'learning.frequent_money.hidden',
      ),
      ['expense|식비|점심|9000'],
    );
    expect(_money.expenses, isEmpty, reason: '길게 누르기는 기록하지 않는다');
  });

  testWidgets('내역 필터를 따르고, 지난달 조회에서는 안 보이고, 빈 목록이면 줄 자체가 없다', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester);
    await tester.tap(find.text('수입'));
    await tester.pumpAndSettle();
    expect(find.text('월급'), findsOneWidget);
    expect(find.text('스타벅스'), findsNothing);
    await tester.tap(find.text('수입'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('자주 쓰는 기록'), findsNothing);

    await _pump(tester, history: false);
    expect(find.text('자주 쓰는 기록'), findsNothing);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '320dp·글자 2배에서도 타일 줄이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 1200);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pump(
            tester,
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
          );
          await tester.scrollUntilVisible(
            find.text('자주 쓰는 기록'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('스타벅스'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

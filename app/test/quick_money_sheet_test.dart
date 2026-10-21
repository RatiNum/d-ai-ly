// 간편 입력 시트 — 분류 → 금액(숫자판·금액 버튼·자주 쓴 금액) → 기록, 그리고 되돌리기.
// 쓸수록 맞춰지는 부분(첫 줄 자동 정렬)은 기록 흉내(history)로 본다.
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/expenses/widgets/quick_money_sheet.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/quick_money_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMoney extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];
  final deletedExpenses = <int>[];
  final deletedIncomes = <int>[];

  /// 분류 이름(없으면 '') → 자주 쓴 금액.
  final frequent = <String, List<int>>{};

  /// 학습 재료(quickHistory 행) — 지출·수입.
  final history = <Map<String, Object?>>[];
  final incomeHistory = <Map<String, Object?>>[];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => [...(income ? incomeHistory : history)];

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
      'date': date,
      'source': source,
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
      'date': date,
      'memo': memo,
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
  }) async => frequent[categories.isEmpty ? '' : categories.first] ?? const [];

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];
}

class _FakeSaving extends SavingService {
  bool allocate = false;
  final calls = <double>[];
  final undone = <SavingReceipt>[];

  @override
  Future<SavingReceipt?> allocateIncomeTracked(
    double amount, {
    int? incomeId,
  }) async {
    calls.add(amount);
    return allocate
        ? SavingReceipt([
            SavingDeposit(
              goalId: 7,
              added: amount,
              statusBefore: 'active',
              statusAfter: 'active',
            ),
          ])
        : null;
  }

  @override
  Future<void> undoReceipt(SavingReceipt receipt) async => undone.add(receipt);

  /// DB 기록 없이 저장 때 받은 영수증으로 되돌리는 길을 본다.
  @override
  Future<SavingReceipt?> releaseIncome(int incomeId) async => null;
}

late _FakeMoney _money;
late _FakeSaving _saving;

/// 학습이 보는 지금 — 일요일 낮 12시(앱 시계와 같다).
final _now = DateTime(2026, 10, 18, 12);

/// [daysAgo] 일 전 [h]:[m] 에 그날 쓴 것을 기록한 행.
Map<String, Object?> _rec(
  String? category,
  int amount,
  int daysAgo,
  int h, {
  int m = 0,
  String? note,
}) {
  final at = DateTime(2026, 10, 18 - daysAgo, h, m);
  return {
    'category': category,
    'note': note,
    'amount': amount.toDouble(),
    'date': ymd(at),
    'created_at': at.toIso8601String(),
  };
}

Future<void> _open(
  WidgetTester tester, {
  QuickMoneyKind kind = QuickMoneyKind.expense,
  String? initialCategory,
  Size size = const Size(400, 900),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        savingServiceProvider.overrideWithValue(_saving),
        quickLearningClockProvider.overrideWithValue(() => _now),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => QuickMoneySheet.show(
                  context,
                  kind: kind,
                  initialCategory: initialCategory,
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// 숫자판의 키(금액 표시의 '0' 과 헷갈리지 않게 누를 수 있는 칸만).
Finder _key(String s) => find.widgetWithText(InkWell, s);

Future<void> _press(WidgetTester tester, List<String> keys) async {
  for (final k in keys) {
    await tester.tap(_key(k));
    await tester.pump();
  }
}

Finder _tile(String label) => find.widgetWithText(InkWell, label);

/// 1단계 격자에 보이는 순서(위 줄부터, 왼쪽부터).
List<String> _gridOrder(WidgetTester tester, List<String> labels) {
  final at = {for (final l in labels) l: tester.getTopLeft(_tile(l))};
  return [...labels]..sort((a, b) {
    final dy = at[a]!.dy.compareTo(at[b]!.dy);
    return dy != 0 ? dy : at[a]!.dx.compareTo(at[b]!.dx);
  });
}

const _defaultExpense = [
  '식비',
  '카페',
  '간식',
  '배달',
  '편의점',
  '장보기',
  '교통',
  '쇼핑',
  '생활용품',
  '문화',
  '의료',
  '기타',
];

Finder get _saveButton => find.byType(FilledButton).last;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _money = _FakeMoney();
    _saving = _FakeSaving();
    appClock = () => DateTime(2026, 10, 18, 12);
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('지출 — 분류·금액·메모·날짜로 기록하고 시트를 닫으며 알린다', (tester) async {
    await _open(tester);
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
    // 기본 12개 분류가 보인다.
    for (final name in [
      '식비',
      '카페',
      '간식',
      '배달',
      '편의점',
      '장보기',
      '교통',
      '쇼핑',
      '생활용품',
      '문화',
      '의료',
      '기타',
    ]) {
      expect(_tile(name), findsOneWidget, reason: name);
    }

    await tester.tap(_tile('간식'));
    await tester.pumpAndSettle();
    // 2단계 — 간식의 금액 버튼(소액).
    for (final s in ['+100', '+500', '+1천', '+5천']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('자주 쓴 금액'), findsNothing); // 기록이 없으면 숨김
    expect(find.text(keepAll('금액을 입력해 주세요')), findsOneWidget);
    expect(tester.widget<FilledButton>(_saveButton).onPressed, isNull);

    await _press(tester, ['3', '5', '00']);
    expect(find.text('3,500'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '편의점 과자');
    await tester.pump();
    // 날짜를 어제로.
    await tester.tap(find.widgetWithText(ActionChip, '오늘'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('어제'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, '어제'), findsOneWidget);

    await tester.tap(find.text(keepAll('3,500원 기록하기')));
    await tester.pumpAndSettle();

    expect(_money.expenses.single, {
      'amount': 3500.0,
      'category': '간식',
      'merchant': '편의점 과자',
      'date': '2026-10-17',
      'source': 'manual',
    });
    expect(find.byType(QuickMoneySheet), findsNothing);
    expect(find.text(keepAll('간식 3,500원을 기록했어요')), findsOneWidget);
    expect(find.text('되돌리기'), findsOneWidget);
  });

  testWidgets('되돌리기는 방금 기록한 지출을 지운다', (tester) async {
    await _open(tester);
    await tester.tap(_tile('카페'));
    await tester.pumpAndSettle();
    await _press(tester, ['4', '5', '00']);
    await tester.tap(_saveButton);
    await tester.pumpAndSettle();
    expect(_money.expenses, hasLength(1));

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_money.deletedExpenses, [101]);
  });

  testWidgets('기타는 분류 없이(NULL), 메모가 없으면 사용처도 비워 기록한다', (tester) async {
    await _open(tester);
    await tester.tap(_tile('기타'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+1만'));
    await tester.pump();
    await tester.tap(_saveButton);
    await tester.pumpAndSettle();
    expect(_money.expenses.single['category'], isNull);
    expect(_money.expenses.single['merchant'], isNull);
    expect(_money.expenses.single['date'], '2026-10-18');
    expect(find.text(keepAll('기타 10,000원을 기록했어요')), findsOneWidget);
  });

  testWidgets('분류를 알고 열면(홈 위젯 버튼) 그 분류의 2단계로 바로 열린다', (tester) async {
    await _open(tester, initialCategory: '간식');
    expect(find.text(keepAll('어디에 썼나요?')), findsNothing);
    expect(find.byTooltip('분류 다시 고르기'), findsOneWidget);
    // 간식의 금액 버튼(소액)이 바로 보인다.
    for (final s in ['+100', '+500', '+1천', '+5천']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    await _press(tester, ['1', '2', '00']);
    await tester.tap(_saveButton);
    await tester.pumpAndSettle();
    expect(_money.expenses.single['category'], '간식');
    expect(_money.expenses.single['amount'], 1200.0);
  });

  testWidgets('이름이 없는 미분류는 열쇠(other)로 2단계를 열고, 모르는 분류는 1단계다', (tester) async {
    await _open(tester, initialCategory: 'other');
    expect(find.byTooltip('분류 다시 고르기'), findsOneWidget);
    expect(find.text('기타'), findsOneWidget);
    await tester.tap(find.byTooltip('분류 다시 고르기'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
    // 닫고 모르는 분류로 다시 연다.
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    await _open(tester, initialCategory: '없는분류');
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
    expect(find.byTooltip('분류 다시 고르기'), findsNothing);
  });

  testWidgets('금액 버튼은 더하고, 지우기는 한 자리, 길게 누르면 모두 지운다', (tester) async {
    await _open(tester);
    await tester.tap(_tile('식비'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+1만'));
    await tester.pump();
    await tester.tap(find.text('+5천'));
    await tester.pump();
    await tester.tap(find.text('+500'));
    await tester.pump();
    expect(find.text('15,500'), findsOneWidget);
    expect(find.text(keepAll('15,500원 기록하기')), findsOneWidget);

    final backspace = find.ancestor(
      of: find.byIcon(Icons.backspace_outlined),
      matching: find.byType(InkWell),
    );
    await tester.tap(backspace);
    await tester.pump();
    expect(find.text('1,550'), findsOneWidget);
    await tester.longPress(backspace);
    await tester.pump();
    expect(find.text(keepAll('금액을 입력해 주세요')), findsOneWidget);
  });

  testWidgets('자주 쓴 금액을 누르면 그 금액이 된다', (tester) async {
    _money.frequent['카페'] = [4500, 5000];
    await _open(tester);
    await tester.tap(_tile('카페'));
    await tester.pumpAndSettle();
    expect(find.text('자주 쓴 금액'), findsOneWidget);
    await _press(tester, ['1']);
    await tester.tap(find.widgetWithText(ActionChip, '4,500원'));
    await tester.pump();
    expect(find.text(keepAll('4,500원 기록하기')), findsOneWidget);
  });

  testWidgets('뒤로 가면 분류를 다시 고를 수 있고 넣던 금액은 남는다', (tester) async {
    await _open(tester);
    await tester.tap(_tile('식비'));
    await tester.pumpAndSettle();
    await _press(tester, ['9', '00', '0']);
    expect(find.text('9,000'), findsOneWidget);
    await tester.tap(find.byTooltip('분류 다시 고르기'));
    await tester.pumpAndSettle();
    await tester.tap(_tile('카페'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('9,000원 기록하기')), findsOneWidget);
    await tester.tap(_saveButton);
    await tester.pumpAndSettle();
    expect(_money.expenses.single['category'], '카페');
  });

  testWidgets('자세히 입력은 지출 폼을 연다', (tester) async {
    await _open(tester);
    await tester.tap(find.text('자세히 입력'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickMoneySheet), findsNothing);
    expect(find.text('지출 추가'), findsOneWidget);
  });

  group('첫 줄 자동 정렬', () {
    // 일요일 낮 12시에 연다 — 주말 점심쯤 간식·배달을 자주 적었다.
    void weekendLunch() => _money.history.addAll([
      for (final d in [1, 7, 8]) _rec('간식', 3000, d, 12, m: 20),
      for (final d in [7, 14]) _rec('배달', 18000, d, 11, m: 40),
      // 교통은 둘째 줄이라 아무리 많아도 끌어올리지 않는다.
      for (final d in [1, 7, 8, 14]) _rec('교통', 1550, d, 12),
      // 평일 점심 식비는 주말에 세지 않는다.
      for (final d in [2, 3, 4]) _rec('식비', 9000, d, 12),
    ]);

    testWidgets('지금 시간쯤 자주 쓴 분류를 첫 줄 앞에 두고 나머지 줄은 그대로다', (tester) async {
      weekendLunch();
      await _open(tester);
      expect(_gridOrder(tester, _defaultExpense), [
        '간식',
        '배달',
        '식비',
        '카페',
        ..._defaultExpense.skip(4),
      ]);
      // 같은 줄(첫 줄)에 놓인다.
      expect(
        tester.getTopLeft(_tile('간식')).dy,
        tester.getTopLeft(_tile('카페')).dy,
      );

      // 열려 있는 동안 새로 기록해도 자리를 바꾸지 않는다(종류를 오가도).
      _money.history.addAll([
        for (final d in [1, 7, 8, 14, 15]) _rec('카페', 4500, d, 12),
      ]);
      await tester.tap(find.text('수입'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('지출'));
      await tester.pumpAndSettle();
      expect(_gridOrder(tester, _defaultExpense).take(4), [
        '간식',
        '배달',
        '식비',
        '카페',
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('분류 편집에서 끄면 돌아와서 손으로 둔 순서로 보인다', (tester) async {
      weekendLunch();
      await _open(tester);
      expect(_gridOrder(tester, _defaultExpense).first, '간식');
      await tester.tap(find.byTooltip('분류 편집'));
      await tester.pumpAndSettle();
      final toggle = find.widgetWithText(
        SwitchListTile,
        keepAll('쓰는 시간에 맞춰 첫 줄 자동 정렬'),
      );
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(await LearningPrefs.enabled('quick_order'), isFalse);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(_gridOrder(tester, _defaultExpense), _defaultExpense);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('꺼 두면 기록이 있어도 손으로 둔 순서다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'learning.quick_order.enabled': false,
      });
      weekendLunch();
      await _open(tester);
      expect(_gridOrder(tester, _defaultExpense), _defaultExpense);
    });

    testWidgets('초기화한 뒤의 기록만 본다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'learning.quick_order.since': DateTime(2026, 10, 12).toIso8601String(),
      });
      weekendLunch(); // 초기화 뒤로는 간식 한 번뿐 — 옮기지 않는다.
      await _open(tester);
      expect(_gridOrder(tester, _defaultExpense), _defaultExpense);
    });
  });

  group('금액 버튼 학습', () {
    // 식비를 보통 32,000원쯤 쓴다(기록 5건).
    void dinners() => _money.history.addAll([
      for (final (i, a) in [28000, 30000, 32000, 35000, 41000].indexed)
        _rec('식비', a, 3 + i, 19),
    ]);

    testWidgets('자주 쓰는 금액에 맞춘 버튼으로 바뀌고, 누르면 그만큼 더한다', (tester) async {
      dinners();
      await _open(tester);
      await tester.tap(_tile('식비'));
      await tester.pumpAndSettle();
      for (final s in ['+1천', '+5천', '+1만', '+5만']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text('+500'), findsNothing);
      for (final s in ['+1만', '+1만', '+1만', '+1천', '+1천']) {
        await tester.tap(find.text(s));
        await tester.pump();
      }
      expect(find.text('32,000'), findsOneWidget);
      // 배우지 않은 분류는 목록의 기본 버튼.
      await tester.tap(find.byTooltip('분류 다시 고르기'));
      await tester.pumpAndSettle();
      await tester.tap(_tile('간식'));
      await tester.pumpAndSettle();
      for (final s in ['+100', '+500', '+1천', '+5천']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    });

    testWidgets('끄면 목록의 기본 버튼', (tester) async {
      SharedPreferences.setMockInitialValues({
        'learning.amount_steps.enabled': false,
      });
      dinners();
      await _open(tester);
      await tester.tap(_tile('식비'));
      await tester.pumpAndSettle();
      for (final s in ['+500', '+1천', '+5천', '+1만']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    });
  });

  group('메모 자동 완성', () {
    void coffees() => _money.history.addAll([
      for (final d in [1, 2, 3]) _rec('카페', 4500, d, 9, note: '스타벅스'),
      _rec('카페', 5000, 4, 9, note: '스타벅스'),
      for (final d in [5, 6]) _rec('카페', 2000, d, 9, note: '메가커피'),
      _rec('카페', 7000, 7, 9, note: '스타벅스 리저브'),
    ]);

    Finder memoChip(String text) => find.widgetWithText(ActionChip, text);

    testWidgets('자주 쓴 메모를 칩으로 보여 주고, 누르면 메모와 자주 쓴 금액을 채운다', (tester) async {
      coffees();
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      // 두 번 이상 쓴 메모만, 많이 쓴 순.
      expect(memoChip('스타벅스'), findsOneWidget);
      expect(memoChip('메가커피'), findsOneWidget);
      expect(memoChip('스타벅스 리저브'), findsNothing);
      // 칩은 메모 칸 바로 아래에 있다.
      expect(
        tester.getTopLeft(memoChip('스타벅스')).dy,
        greaterThan(tester.getBottomLeft(find.byType(TextField)).dy),
      );

      await tester.tap(memoChip('스타벅스'));
      await tester.pumpAndSettle();
      expect(find.text('4,500'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '스타벅스',
      );
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();
      expect(_money.expenses.single['merchant'], '스타벅스');
      expect(_money.expenses.single['amount'], 4500.0);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('치는 동안 친 글자로 거르고, 금액이 있으면 금액은 그대로 둔다', (tester) async {
      coffees();
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      await _press(tester, ['3', '8', '00']);
      await tester.enterText(find.byType(TextField), '스타');
      await tester.pump();
      expect(memoChip('스타벅스'), findsOneWidget);
      expect(memoChip('스타벅스 리저브'), findsOneWidget); // 한 번 쓴 것도 친 글자가 맞으면
      expect(memoChip('메가커피'), findsNothing);
      await tester.tap(memoChip('스타벅스 리저브'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '스타벅스 리저브',
      );
      expect(find.text(keepAll('3,800원 기록하기')), findsOneWidget);
    });

    testWidgets('수입은 메모 칸의 메모를 칩으로', (tester) async {
      _money.incomeHistory.addAll([
        for (final d in [10, 40]) _rec('용돈', 100000, d, 9, note: '엄마'),
      ]);
      await _open(tester, kind: QuickMoneyKind.income);
      await tester.tap(_tile('용돈'));
      await tester.pumpAndSettle();
      await tester.tap(memoChip('엄마'));
      await tester.pumpAndSettle();
      expect(find.text('100,000'), findsOneWidget);
    });

    testWidgets('끄면 메모 칩이 없다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'learning.memo_suggest.enabled': false,
      });
      coffees();
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      expect(find.byType(ActionChip), findsWidgets); // 날짜 칩
      expect(memoChip('스타벅스'), findsNothing);
    });
  });

  group('수입', () {
    testWidgets('분류·금액·메모로 기록하고 수입 폼처럼 저축 목표에 배분한다', (tester) async {
      await _open(tester, kind: QuickMoneyKind.income);
      expect(find.text(keepAll('어디서 들어왔나요?')), findsOneWidget);
      for (final name in [
        '월급',
        '상여금',
        '용돈',
        '알바',
        '부수입',
        '투자',
        '이자',
        '환급',
        '기타',
      ]) {
        expect(_tile(name), findsOneWidget, reason: name);
      }
      await tester.tap(_tile('월급'));
      await tester.pumpAndSettle();
      expect(find.text('메모 (선택)'), findsOneWidget);
      for (final s in ['+100만', '+100만', '+100만', '+10만', '+10만']) {
        await tester.tap(find.text(s));
        await tester.pump();
      }
      expect(find.text('3,200,000'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '10월 월급');
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(_money.incomes.single, {
        'amount': 3200000.0,
        'category': '월급',
        'date': '2026-10-18',
        'memo': '10월 월급',
      });
      expect(_saving.calls, [3200000.0]);
      expect(find.text(keepAll('월급 3,200,000원을 기록했어요')), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_money.deletedIncomes, [201]);
    });

    testWidgets('저축 목표에 배분된 수입도 되돌리면 넣은 돈까지 뺀다', (tester) async {
      _saving.allocate = true;
      await _open(tester, kind: QuickMoneyKind.income);
      await tester.tap(_tile('용돈'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+5만'));
      await tester.pump();
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();
      expect(_saving.calls, [50000.0]);
      expect(find.text(keepAll('용돈 50,000원을 기록했어요')), findsOneWidget);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_money.deletedIncomes, [201]);
      expect(_saving.undone.single.total, 50000);
      expect(find.text(keepAll('저축 목표에 넣은 50,000원까지 되돌렸어요')), findsOneWidget);
    });

    testWidgets('지출 ↔ 수입 전환은 제목과 분류를 바꾼다', (tester) async {
      await _open(tester);
      await tester.tap(find.text('수입'));
      await tester.pumpAndSettle();
      expect(find.text(keepAll('어디서 들어왔나요?')), findsOneWidget);
      expect(_tile('월급'), findsOneWidget);
      expect(_tile('식비'), findsNothing);
      await tester.tap(find.text('자세히 입력'));
      await tester.pumpAndSettle();
      expect(find.text('수입 추가'), findsOneWidget);
    });

    testWidgets('가계부 수입 줄은 메모를 부제로 보여 준다', (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            expensesProvider.overrideWith((ref, m) async => []),
            // 화면은 지금 달을 연다 — 어느 달을 물어도 같은 한 줄을 준다.
            incomesProvider.overrideWith(
              (ref, m) async => [
                {
                  'id': 1,
                  'amount': 3200000,
                  'category': '월급',
                  'memo': '10월 월급',
                  'date': '$m-01',
                  'created_at': '$m-01 09:00:00',
                },
              ],
            ),
            budgetsProvider.overrideWith((ref) async => []),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('ko'),
            home: const ExpensesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.ancestor(
        of: find.text('10월 월급'),
        matching: find.byType(ListTile),
      );
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('월급')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.byIcon(Icons.payments_rounded)),
        findsOneWidget,
      );
    });
  });

  group('맥 키보드', () {
    testWidgets('숫자 키는 금액, Backspace 는 한 자리, Enter 는 기록', (tester) async {
      await _open(tester);
      await tester.tap(_tile('교통'));
      await tester.pumpAndSettle();
      for (final k in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.numpad5,
        LogicalKeyboardKey.digit0,
        LogicalKeyboardKey.digit0,
      ]) {
        await tester.sendKeyEvent(k);
      }
      await tester.pump();
      expect(find.text('12,500'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(find.text('1,250'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_money.expenses.single['amount'], 1250.0);
      expect(_money.expenses.single['category'], '교통');
      expect(find.text(keepAll('교통 1,250원을 기록했어요')), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('0원에서 Enter 는 기록하지 않는다', (tester) async {
      await _open(tester);
      await tester.tap(_tile('교통'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_money.expenses, isEmpty);
      expect(find.byType(QuickMoneySheet), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('Esc 는 2단계에서 분류로, 1단계에서 시트를 닫는다', (tester) async {
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(QuickMoneySheet), findsNothing);
      expect(_money.expenses, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('메모 칸에 초점이 있으면 숫자 키를 가로채지 않고, Esc 는 칸만 놓는다', (tester) async {
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.pump();
      expect(find.text('3'), findsWidgets);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      // 금액은 그대로 3원.
      expect(find.text(keepAll('3원 기록하기')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(QuickMoneySheet), findsOneWidget);
      // 칸을 놓았으니 다시 금액으로 간다.
      await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
      await tester.pump();
      expect(find.text(keepAll('37원 기록하기')), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('한글 조합 중에는 숫자·Esc 도 앱이 쓰지 않고 IME 에 돌려준다', (tester) async {
      await _open(tester);
      await tester.tap(_tile('간식'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '과',
          selection: TextSelection.collapsed(offset: 1),
          composing: TextRange(start: 0, end: 1),
        ),
      );
      await tester.pump();
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit7), isFalse);
      await tester.pump();
      expect(find.text(keepAll('금액을 입력해 주세요')), findsOneWidget);
      // 조합이 끝나지 않았으면 Esc 로 칸을 놓지도 않는다(조합 취소는 IME 몫).
      expect(await simulateKeyDownEvent(LogicalKeyboardKey.escape), isFalse);
      await simulateKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('날짜 메뉴가 열려 있으면 Esc 는 메뉴만 닫는다', (tester) async {
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, '오늘'));
      await tester.pumpAndSettle();
      expect(find.text('어제'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('어제'), findsNothing);
      expect(find.byTooltip('분류 다시 고르기'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('Tab 은 숫자판을 건너뛰고 메모·기록 버튼으로 간다', (tester) async {
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+1천'));
      await tester.pump();
      final seen = <String?>[];
      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final label = FocusManager.instance.primaryFocus?.debugLabel;
        seen.add(label);
        if (label == 'quickMemo') break;
      }
      // 숫자판 키(열두 칸)를 지나지 않고 몇 번 만에 메모 칸에 닿는다.
      expect(seen.length, lessThanOrEqualTo(8), reason: '$seen');
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  testWidgets('메모 칸에 들어가면 숫자판을 접고, 나오면 다시 편다', (tester) async {
    await _open(tester);
    await tester.tap(_tile('카페'));
    await tester.pumpAndSettle();
    expect(_key('7'), findsOneWidget);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(_key('7'), findsNothing);
    // 메모·기록 버튼은 그대로 보인다.
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(_saveButton.hitTestable(), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(_key('7'), findsOneWidget);
  });

  group('접근성', () {
    testWidgets('분류 타일은 이름 붙은 버튼이고 누름 자리가 48 이상이다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      expect(
        tester.getSemantics(_tile('카페')),
        matchesSemantics(
          label: '카페',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      final size = tester.getSize(_tile('카페'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('금액 버튼·지우기 키는 하는 일을 읽어 준다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      await tester.tap(_tile('카페'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('1,000원 더하기'), findsOneWidget);
      expect(find.bySemanticsLabel('한 자리 지우기'), findsOneWidget);
      expect(find.bySemanticsLabel('금액 0원'), findsOneWidget);
      handle.dispose();
    });

    for (final (w, h) in [(320.0, 640.0), (320.0, 568.0)]) {
      testWidgets('${w.toInt()}x${h.toInt()}·글자 200% 에서 넘치지 않고 기록 버튼에 닿는다', (
        tester,
      ) async {
        await _open(tester, size: Size(w, h), textScale: 2);
        expect(tester.takeException(), isNull);
        // 분류 12개는 큰 글씨에서 한 화면을 넘어 격자가 굴러간다.
        await tester.ensureVisible(_tile('생활용품'));
        await tester.pumpAndSettle();
        await tester.tap(_tile('생활용품'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('+5만'));
        await tester.pump();
        expect(_saveButton.hitTestable(), findsOneWidget);
        // 숫자판까지 굴려 눌러도 금액은 보인다.
        await tester.ensureVisible(find.text('5'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('5'));
        await tester.pump();
        expect(find.text('500,005').hitTestable(), findsOneWidget);
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_saveButton.hitTestable(), findsOneWidget);
      });
    }
  });
}

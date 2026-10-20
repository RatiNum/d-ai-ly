// 시간대 예측 카드·칩 — macOS 시연(마우스)에서 끝에서 끝까지.
//
// 평소 이 시간쯤 기록하던 지출을 홈 카드와 입력바 칩 줄 맨 앞에서 묻는다. [기록]은 간편
// 입력과 같은 경로로 바로 저장하고 되돌리기를 달며, 저장하면 오늘 몫을 적었으니 제안이
// 내려간다. [오늘은 아니에요]는 오늘만 숨긴다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/suggestions/data/suggestion_records.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/features/suggestions/suggestion_providers.dart';
import 'package:daily_app/features/suggestions/widgets/time_pattern_card.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2026-10-20 화요일 12:30.
final _now = DateTime(2026, 10, 20, 12, 30);

PatternRecord _lunch(int day, {String date = ''}) => PatternRecord(
  category: '식비',
  merchant: null,
  amount: 9000,
  date: date.isEmpty ? '2026-10-${day.toString().padLeft(2, '0')}' : date,
  createdAt: DateTime(2026, 10, day, 12, 30),
);

class _Records extends SuggestionRecords {
  _Records(this.rows);

  final List<PatternRecord> rows;

  @override
  Future<List<PatternRecord>> expensesCreatedSince(DateTime from) async => [
    for (final r in rows)
      if (!r.createdAt.isBefore(from)) r,
  ];
}

/// 저장하면 기기 기록에도 들어가는 가짜 가계부.
class _Expenses extends ExpensesRepository {
  _Expenses(this.records);

  final List<PatternRecord> records;
  final saved = <Map<String, Object?>>[];
  final deleted = <int>[];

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
    saved.add({
      'amount': amount,
      'category': category,
      'merchant': merchant,
      'date': date,
    });
    records.add(
      PatternRecord(
        category: category,
        merchant: merchant,
        amount: amount.round(),
        date: date!,
        createdAt: _now,
      ),
    );
    return saved.length;
  }

  @override
  Future<void> deleteExpense(int id) async {
    deleted.add(id);
    records.removeWhere((r) => r.createdAt == _now);
  }

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];
}

class _Connected extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _EmptyLog extends InteractionRepository {
  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      const [];
}

void main() {
  late List<PatternRecord> records;
  late _Expenses expenses;

  setUp(() {
    appClock = () => _now;
    records = [_lunch(13), _lunch(14), _lunch(15)];
    expenses = _Expenses(records);
  });
  tearDown(() => appClock = DateTime.now);

  Future<void> pump(WidgetTester tester, {required Widget body}) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expensesRepositoryProvider.overrideWithValue(expenses),
          timePatternLearningProvider.overrideWith(
            (ref) => TimePatternLearning(
              records: _Records(records),
              clock: () => _now,
            ),
          ),
          apiServiceProvider.overrideWithValue(ApiService()),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(_EmptyLog()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: Scaffold(body: body),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final prompt = keepAll('평소 이 시간쯤 — 점심 식비 9,000원 기록할까요?');
  final saved = keepAll('식비 9,000원을 기록했어요');
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('홈 카드 [기록]은 바로 저장하고 되돌리기를 단다 — 적었으니 카드가 내려간다', (tester) async {
    await pump(tester, body: ListView(children: const [TimePatternCard()]));
    expect(find.text(prompt), findsOneWidget);

    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(expenses.saved.single, {
      'amount': 9000.0,
      'category': '식비',
      'merchant': null,
      'date': '2026-10-20',
    });
    expect(find.text(saved), findsOneWidget);
    expect(find.text(prompt), findsNothing, reason: '오늘 몫을 적었다');

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(expenses.deleted, [1]);
    expect(find.text(prompt), findsOneWidget, reason: '지웠으니 다시 묻는다');
  }, variant: macOS);

  testWidgets('[오늘은 아니에요]는 오늘만 숨기고 기기에 기억한다', (tester) async {
    await pump(tester, body: ListView(children: const [TimePatternCard()]));
    await tester.tap(find.text('오늘은 아니에요'));
    await tester.pumpAndSettle();
    expect(find.text(prompt), findsNothing);
    expect(expenses.saved, isEmpty);
    final d = await const TimePatternStore().dismissals();
    expect(d.values.single.hiddenOn, '2026-10-20');
  }, variant: macOS);

  testWidgets('제안이 없으면 카드는 자리를 차지하지 않는다', (tester) async {
    records.removeLast();
    await pump(tester, body: ListView(children: const [TimePatternCard()]));
    expect(find.byType(Card), findsNothing);
  }, variant: macOS);

  testWidgets('입력바 칩 줄 맨 앞 — 누르면 기록, 오른쪽 클릭으로 오늘은 숨긴다', (tester) async {
    await pump(tester, body: const BottomInputBar());
    expect(find.text('점심 식비 9,000원'), findsNothing, reason: '누르기 전');
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    final chip = find.widgetWithText(ActionChip, '점심 식비 9,000원');
    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.byIcon(Icons.schedule_rounded)),
      findsOneWidget,
    );

    await tester.tap(chip, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('오늘은 아니에요'));
    await tester.pumpAndSettle();
    expect(find.text('점심 식비 9,000원'), findsNothing);
    expect(expenses.saved, isEmpty);
  }, variant: macOS);

  testWidgets('입력바 칩을 누르면 바로 기록하고 입력창에는 포커스가 남는다', (tester) async {
    await pump(tester, body: const BottomInputBar());
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('점심 식비 9,000원'));
    await tester.pumpAndSettle();
    expect(expenses.saved.single['amount'], 9000.0);
    expect(find.text(saved), findsOneWidget);
    expect(find.text('점심 식비 9,000원'), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue);
  }, variant: macOS);

  testWidgets('학습을 끄면 카드도 칩도 없다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TimePatternLearning(records: _Records(records)).setEnabled(false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expensesRepositoryProvider.overrideWithValue(expenses),
          timePatternLearningProvider.overrideWith(
            (ref) => TimePatternLearning(
              records: _Records(records),
              clock: () => _now,
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const Scaffold(body: TimePatternCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(prompt), findsNothing);
  }, variant: macOS);
}

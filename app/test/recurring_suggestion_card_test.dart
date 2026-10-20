// 가계부 맨 위 '매달 반복으로 등록할까요?' 카드 — macOS 마우스로 [등록]·[되돌리기]·[아니요].
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/recurrence/recurring_detect.dart';
import 'package:daily_app/features/recurrence/recurring_learning.dart';
import 'package:daily_app/features/recurrence/widgets/recurring_suggestion_card.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _netflix = RecurringSeries(
  income: false,
  category: '구독',
  label: '넷플릭스',
  amount: 13500,
  day: 15,
  months: 3,
  latestId: 7,
  latestDate: '2026-10-15',
);

const _salary = RecurringSeries(
  income: true,
  category: '월급',
  label: null,
  amount: 3000000,
  day: 25,
  months: 2,
  latestId: 3,
  latestDate: '2026-09-25',
);

class _Learning extends RecurringDetectLearning {
  _Learning(this.found);

  final List<RecurringSeries> found;
  final registered = <RecurringSeries>[];
  final undone = <RecurringRegistration>[];

  @override
  Future<List<RecurringSeries>> detect({DateTime? now}) async => found;

  @override
  Future<void> dismiss(RecurringSeries s) async => found.remove(s);

  @override
  Future<RecurringRegistration?> register(
    RecurringSeries s, {
    Future<void> Function()? expand,
  }) async {
    registered.add(s);
    found.remove(s);
    return RecurringRegistration(
      series: s,
      maxIdBefore: 9,
      recurDayBefore: null,
    );
  }

  @override
  Future<bool> undo(RecurringRegistration r, {SavingService? saving}) async {
    undone.add(r);
    found.insert(0, r.series);
    return false;
  }
}

class _Expenses extends ExpensesRepository {
  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];
}

void main() {
  Future<_Learning> pump(
    WidgetTester tester,
    List<RecurringSeries> found,
  ) async {
    final learning = _Learning(found);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recurringDetectLearningProvider.overrideWithValue(learning),
          expensesRepositoryProvider.overrideWithValue(_Expenses()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const Scaffold(
            body: SingleChildScrollView(child: RecurringSuggestionCard()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return learning;
  }

  String plain(String s) => s.replaceAll('⁠', '');

  Finder textContaining(String part) => find.byWidgetPredicate(
    (w) => w is Text && plain(w.data ?? '').contains(part),
  );

  testWidgets('지출 카드는 한 번에 하나, [등록] 뒤 되돌리기로 원래대로', (tester) async {
    final learning = await pump(tester, [_netflix, _salary]);
    expect(
      textContaining('넷플릭스 13,500원이 매달 15일쯤 나가요. 매달 반복으로 등록할까요?'),
      findsOneWidget,
    );
    expect(textContaining('월급'), findsNothing, reason: '카드는 하나씩');

    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();
    expect(learning.registered, [_netflix]);
    expect(textContaining('매달 15일 넷플릭스 13,500원을 반복으로 등록했어요'), findsOneWidget);
    expect(
      textContaining('월급 3,000,000원이 매달 25일쯤 들어와요'),
      findsOneWidget,
      reason: '다음 반복이 이어서 뜬다',
    );

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(learning.undone.single.series, _netflix);
    expect(textContaining('반복 등록을 되돌렸어요'), findsOneWidget);
    expect(textContaining('넷플릭스 13,500원이 매달 15일쯤 나가요'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('[아니요]는 그 반복을 다시 묻지 않는다, 물을 것이 없으면 자리도 없다', (tester) async {
    final learning = await pump(tester, [_salary]);
    expect(
      textContaining('월급 3,000,000원이 매달 25일쯤 들어와요. 매달 반복으로 등록할까요?'),
      findsOneWidget,
    );
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    expect(learning.found, isEmpty);
    expect(find.byType(Card), findsNothing);
    expect(textContaining('이 반복은 다시 묻지 않을게요'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}

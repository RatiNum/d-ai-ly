// 검색 화면 — 종류 칩과 건수, 읽기 쉬운 결과·찾은 말 강조, 최근 검색, 결과를 눌러 그
// 기록의 시트 열기(종류마다).
import 'dart:async';

import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/expense_form.dart';
import 'package:daily_app/features/expenses/widgets/income_form.dart';
import 'package:daily_app/features/expenses/widgets/money_actions.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/features/search/data/recent_searches.dart';
import 'package:daily_app/features/search/data/search_repository.dart';
import 'package:daily_app/features/search/presentation/search_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/widgets/empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 찾는 말이 이름이나 분류에 들어 있는 결과만 돌려주는 가짜 검색(순서는 넣은 그대로).
class _FakeSearch extends SearchRepository {
  _FakeSearch(this.hits, this.rows);

  final List<SearchHit> hits;
  final Map<(SearchKind, int), Map<String, dynamic>> rows;
  final queries = <String>[];

  @override
  Future<SearchResults> search(String query) async {
    final q = query.trim();
    queries.add(q);
    if (q.isEmpty) return SearchResults.empty;
    return SearchResults([
      for (final h in hits)
        if (h.title.contains(q) || (h.category?.contains(q) ?? false)) h,
    ]);
  }

  /// 있으면 행 읽기를 이것이 끝날 때까지 붙잡는다(기기 DB 가 느린 순간).
  Completer<void>? hold;

  @override
  Future<Map<String, dynamic>?> loadRow(SearchKind kind, int id) async {
    await hold?.future;
    return rows[(kind, id)];
  }
}

class _Expenses extends ExpensesRepository {
  _Expenses(this.onDelete);

  final void Function(int id) onDelete;

  @override
  Future<void> deleteExpense(int id) async => onDelete(id);

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];
}

class _Calendar extends CalendarRepository {
  @override
  Future<List<Map<String, dynamic>>> getAllEvents() async => const [];
}

class _Goals extends GoalsRepository {
  @override
  Future<GoalProgress> getProgress(int goalId) async =>
      GoalProgress(goalId: goalId, total: 0, done: 0);
}

class _Tasks extends TasksRepository {
  @override
  Future<List<Map<String, dynamic>>> getTasksByGoal(int goalId) async =>
      const [];
}

class _Saving extends SavingService {
  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async => null;
}

const _hits = [
  SearchHit(
    kind: SearchKind.event,
    id: 1,
    title: '카페 모임',
    date: '2026-10-21',
    time: '15:00',
  ),
  SearchHit(
    kind: SearchKind.expense,
    id: 2,
    title: '카페 마마스',
    date: '2026-10-20',
    amount: 12000,
    category: '카페',
  ),
  SearchHit(
    kind: SearchKind.expense,
    id: 3,
    title: '스타벅스',
    date: '2026-10-05',
    amount: 4500,
    category: '카페',
  ),
  SearchHit(
    kind: SearchKind.income,
    id: 4,
    title: '카페 알바비',
    date: '2026-10-10',
    amount: 300000,
    category: '알바',
  ),
  SearchHit(
    kind: SearchKind.goal,
    id: 5,
    title: '카페 창업',
    status: 'active',
    goalType: 'project',
  ),
  SearchHit(
    kind: SearchKind.task,
    id: 6,
    title: '카페 메뉴 정리',
    date: '2026-10-22',
    goalTitle: '카페 창업',
  ),
];

Map<(SearchKind, int), Map<String, dynamic>> _rows() => {
  (SearchKind.event, 1): {
    'id': 1,
    'title': '카페 모임',
    'date': '2026-10-21',
    'time': '15:00',
    'alarm_yn': 0,
    'repeat': 'none',
  },
  (SearchKind.expense, 2): {
    'id': 2,
    'amount': 12000.0,
    'merchant': '카페 마마스',
    'category': '카페',
    'date': '2026-10-20',
  },
  (SearchKind.expense, 3): {
    'id': 3,
    'amount': 4500.0,
    'merchant': '스타벅스',
    'category': '카페',
    'date': '2026-10-05',
  },
  (SearchKind.income, 4): {
    'id': 4,
    'amount': 300000.0,
    'category': '알바',
    'memo': '카페 알바비',
    'date': '2026-10-10',
  },
  (SearchKind.goal, 5): {
    'id': 5,
    'title': '카페 창업',
    'type': 'project',
    'status': 'active',
    'progress': 0,
  },
  (SearchKind.task, 6): {
    'id': 6,
    'goal_id': 5,
    'title': '카페 메뉴 정리',
    'scheduled_date': '2026-10-22',
    'is_done': 0,
  },
};

void main() {
  late _FakeSearch search;
  late List<int> deleted;

  setUp(() {
    appClock = () => DateTime(2026, 10, 21, 10);
    SharedPreferences.setMockInitialValues({});
    search = _FakeSearch([..._hits], _rows());
    deleted = [];
  });
  tearDown(() => appClock = DateTime.now);

  /// 홈 버튼으로 검색 화면을 연다(Esc 로 닫히는지 보려고 위에 쌓는다).
  Future<void> pumpSearch(WidgetTester tester) async {
    // 결과가 모두 한 화면에 들어오게 길쭉한 창.
    tester.view.physicalSize = const Size(480, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expensesRepositoryProvider.overrideWithValue(
            _Expenses((id) {
              deleted.add(id);
              search.hits.removeWhere(
                (h) => h.kind == SearchKind.expense && h.id == id,
              );
              search.rows.remove((SearchKind.expense, id));
            }),
          ),
          calendarRepositoryProvider.overrideWithValue(_Calendar()),
          goalsRepositoryProvider.overrideWithValue(_Goals()),
          tasksRepositoryProvider.overrideWithValue(_Tasks()),
          savingServiceProvider.overrideWithValue(_Saving()),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SearchScreen(repository: search),
                  ),
                ),
                child: const Text('home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

  /// 결과의 이름·부제는 어절 단위 줄바꿈(keepAll)을 걸어 그린다.
  Finder shown(String text) => find.text(keepAll(text));

  Finder tile(String title) =>
      find.ancestor(of: shown(title), matching: find.byType(ListTile));

  testWidgets('종류 칩 — 결과가 있으면 건수를 달고, 고른 종류만 남긴다', (tester) async {
    await pumpSearch(tester);
    // 검색 전에는 이름만.
    for (final label in ['전체', '일정', '지출', '수입', '목표', '할 일']) {
      expect(chip(label), findsOneWidget, reason: label);
    }

    await type(tester, '카페');
    for (final label in ['전체 6', '일정 1', '지출 2', '수입 1', '목표 1', '할 일 1']) {
      expect(chip(label), findsOneWidget, reason: label);
    }
    // 전체 보기는 종류마다 머리가 있다.
    expect(find.text('지출 2'), findsNWidgets(2));
    expect(shown('카페 모임'), findsOneWidget);

    await tester.tap(chip('지출 2'));
    await tester.pumpAndSettle();
    expect(shown('카페 마마스'), findsOneWidget);
    expect(shown('스타벅스'), findsOneWidget);
    expect(shown('카페 모임'), findsNothing);
    expect(shown('카페 창업'), findsNothing);
    expect(find.text('지출 2'), findsOneWidget, reason: '한 종류만 볼 때는 머리가 없다');

    // 고른 종류에 맞는 게 없으면 '찾은 기록이 없어요'.
    await type(tester, '알바');
    expect(find.byType(ListTile), findsNothing);
    expect(find.text(keepAll('찾은 기록이 없어요')), findsOneWidget);

    await tester.tap(chip('전체 1'));
    await tester.pumpAndSettle();
    expect(shown('카페 알바비'), findsOneWidget);
  });

  testWidgets('결과 — 금액·날짜·시각·상태를 읽기 쉽게, 찾은 말은 굵게', (tester) async {
    await pumpSearch(tester);
    await type(tester, '카페');

    for (final line in [
      '오늘 오후 3:00',
      '-12,000원 · 어제 · 카페',
      '-4,500원 · 10월 5일 (월) · 카페',
      '+300,000원 · 10월 10일 (토) · 알바',
      '프로젝트 · 진행 중',
      '내일 · 카페 창업',
    ]) {
      expect(shown(line), findsOneWidget, reason: line);
    }

    final title = tester.widget<Text>(
      find.descendant(of: tile('카페 마마스'), matching: shown('카페 마마스')),
    );
    final spans = (title.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.map((s) => s.text!.replaceAll('\u2060', '')), ['카페', ' 마마스']);
    expect(spans.first.style?.fontWeight, FontWeight.w800);
    expect(spans.last.style?.fontWeight, isNot(FontWeight.w800));
  });

  testWidgets('최근 검색 — 다시 찾기, 하나 지우기, 모두 지우기, 찾은 말이 남는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      RecentSearchStore.prefsKey: ['월급', '스타벅스'],
    });
    await pumpSearch(tester);
    expect(find.text(keepAll('최근 검색')), findsOneWidget);
    expect(find.text('월급'), findsOneWidget);

    // 누르면 그 말로 다시 찾는다.
    await tester.tap(find.text('스타벅스'));
    await tester.pumpAndSettle();
    expect(search.queries.last, '스타벅스');
    expect(shown('-4,500원 · 10월 5일 (월) · 카페'), findsOneWidget);

    // 검색어를 지우면 최근 검색이 다시 보이고, 방금 쓴 말이 맨 앞이다.
    await tester.tap(find.byTooltip('검색어 지우기'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(RecentSearchStore.prefsKey), ['스타벅스', '월급']);

    // 키보드의 검색 버튼으로 낸 말도 남는다.
    await type(tester, '카페');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(prefs.getStringList(RecentSearchStore.prefsKey), [
      '카페',
      '스타벅스',
      '월급',
    ]);
    await tester.tap(find.byTooltip('검색어 지우기'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip("'월급' 지우기"));
    await tester.pumpAndSettle();
    expect(find.text('월급'), findsNothing);
    expect(prefs.getStringList(RecentSearchStore.prefsKey), ['카페', '스타벅스']);

    await tester.tap(find.text('모두 지우기'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('최근 검색')), findsNothing);
    expect(prefs.containsKey(RecentSearchStore.prefsKey), isFalse);
    // 빈 화면 안내로 돌아간다.
    expect(find.byType(EmptyState), findsOneWidget);
  });

  group('결과를 누르면 그 기록이 열린다', () {
    testWidgets('지출 — 수정 시트, 삭제하면 결과에서 빠진다', (tester) async {
      await pumpSearch(tester);
      await type(tester, '카페');
      await tester.tap(tile('카페 마마스'));
      await tester.pumpAndSettle();

      final sheet = tester.widget<ExpenseFormSheet>(
        find.byType(ExpenseFormSheet),
      );
      expect(sheet.expense?['id'], 2);
      expect(sheet.month, '2026-10');
      // 누른 검색어는 최근 검색에 남는다.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(RecentSearchStore.prefsKey), ['카페']);

      // 시트의 '삭제' → 확인 → 지우고, 다시 찾은 결과에서 빠진다.
      Navigator.of(
        tester.element(find.byType(ExpenseFormSheet)),
      ).pop(MoneyFormResult.delete);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '삭제'));
      await tester.pumpAndSettle();
      expect(deleted, [2]);
      expect(shown('카페 마마스'), findsNothing);
      expect(chip('지출 1'), findsOneWidget);
    });

    testWidgets('수입 — 수정 시트(빨리 두 번 눌러도 하나만)', (tester) async {
      await pumpSearch(tester);
      await type(tester, '카페');
      // 행을 읽는 사이에 한 번 더 눌러도 시트는 하나.
      search.hold = Completer<void>();
      await tester.tap(tile('카페 알바비'));
      await tester.pump();
      await tester.tap(tile('카페 알바비'));
      await tester.pump();
      search.hold!.complete();
      await tester.pumpAndSettle();
      final sheet = tester.widget<IncomeFormSheet>(
        find.byType(IncomeFormSheet),
      );
      expect(sheet.income?['id'], 4);
      expect(sheet.month, '2026-10');
    });

    testWidgets('일정 — 일정 수정 시트, 닫으면 다시 찾는다', (tester) async {
      await pumpSearch(tester);
      await type(tester, '카페');
      await tester.tap(tile('카페 모임'));
      await tester.pumpAndSettle();
      final sheet = tester.widget<EventFormSheet>(find.byType(EventFormSheet));
      expect(sheet.event?['id'], 1);

      final before = search.queries.length;
      Navigator.of(tester.element(find.byType(EventFormSheet))).pop();
      await tester.pumpAndSettle();
      expect(search.queries.length, greaterThan(before));
      expect(search.queries.last, '카페');
    });

    testWidgets('목표 — 목표 상세, 할 일 — 그 목표의 상세', (tester) async {
      await pumpSearch(tester);
      await type(tester, '카페');
      await tester.tap(tile('카페 창업'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GoalDetailSheet>(find.byType(GoalDetailSheet)).goal['id'],
        5,
      );
      Navigator.of(tester.element(find.byType(GoalDetailSheet))).pop();
      await tester.pumpAndSettle();

      await tester.tap(tile('카페 메뉴 정리'));
      await tester.pumpAndSettle();
      final goal = tester
          .widget<GoalDetailSheet>(find.byType(GoalDetailSheet))
          .goal;
      expect((goal['id'], goal['title']), (5, '카페 창업'));
    });

    testWidgets('그새 지워진 기록이면 알리고 목록을 다시 맞춘다', (tester) async {
      await pumpSearch(tester);
      await type(tester, '카페');
      search.rows.remove((SearchKind.expense, 3));
      search.hits.removeWhere((h) => h.id == 3);
      await tester.tap(tile('스타벅스'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseFormSheet), findsNothing);
      expect(
        find.text(keepAll('이 기록을 찾지 못했어요. 이미 지웠을 수 있어요.')),
        findsOneWidget,
      );
      expect(shown('스타벅스'), findsNothing);
    });
  });
}

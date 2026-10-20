// 즐겨찾기 — macOS 시연(마우스·키보드)에서 입력바 끝에서 끝까지.
//
// 같은 문장을 30일 안에 세 번째로 저장하면 입력창 위에서 한 번 묻는다. 둔 것은 칩 줄의
// 시간대 제안 다음, 최근 입력 앞에 별로 붙고, 누르면 평소 경로로 보낸다(간편 입력
// 즐겨찾기는 바로 저장). 오른쪽 클릭으로 뺀다. [아니요]면 다시 묻지 않는다.
import 'dart:convert';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/suggestions/data/favorites.dart';
import 'package:daily_app/features/suggestions/data/suggestion_records.dart';
import 'package:daily_app/features/suggestions/suggestion_providers.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  final texts = <String>[];

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    texts.add(text);
    final amount = int.parse(RegExp(r'\d+').firstMatch(text)!.group(0)!);
    return {
      'success': true,
      'message': '처리했어요.',
      'functions_called': [
        {
          'name': 'add_expense',
          'arguments': {
            'amount': amount,
            'category': '카페',
            'merchant': text.split(' ').first,
          },
        },
      ],
    };
  }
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

class _Log extends InteractionRepository {
  _Log(this.rows);

  final List<Map<String, Object?>> rows;

  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    rows.insert(0, {
      'input_text': inputText,
      'functions_json': jsonEncode(functions),
      'source': source,
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
    });
    return rows.length;
  }

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      rows.take(limit).toList();
}

class _Expenses extends ExpensesRepository {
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
    saved.add({'amount': amount, 'category': category, 'merchant': merchant});
    return saved.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deleted.add(id);

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];
}

Map<String, Object?> _row(String text, {int daysAgo = 0}) => {
  'input_text': text,
  'functions_json': jsonEncode([
    {
      'name': 'add_expense',
      'arguments': {'amount': 1},
    },
  ]),
  'source': 'backend',
  'occurred_at': DateTime.now()
      .toUtc()
      .subtract(Duration(days: daysAgo))
      .toIso8601String(),
};

void main() {
  late _Api api;
  late _Expenses expenses;
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    api = _Api();
    expenses = _Expenses();
    final log = _Log([
      _row('커피 4500', daysAgo: 1),
      _row('어제 커피 4500', daysAgo: 2),
      _row('점심 9000', daysAgo: 3),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(log),
          expensesRepositoryProvider.overrideWithValue(expenses),
          suggestionRecordsProvider.overrideWithValue(_NoRecords()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const Scaffold(
            body: SizedBox.expand(),
            bottomNavigationBar: BottomInputBar(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(BottomInputBar)),
    );
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
  }

  List<String> chipLabels(WidgetTester tester) => [
    for (final c in tester.widgetList<ActionChip>(find.byType(ActionChip)))
      ((c.label as ConstrainedBox).child! as Text).data!,
  ];

  final offer = "'커피 4500'을 즐겨찾기로 둘까요?";
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('세 번째로 저장하면 한 번 묻고, [두기]면 칩 줄의 최근 입력 앞에 별로 붙는다', (tester) async {
    await pump(tester);
    await send(tester, '커피 4500');
    expect(find.text(offer), findsOneWidget);
    expect(find.text('되돌리기'), findsOneWidget, reason: '결과 스낵바는 그대로');

    await tester.tap(find.text('두기'));
    await tester.pumpAndSettle();
    expect(find.text(offer), findsNothing);
    expect(await const FavoritesStore().favorites(), [
      const Favorite.text('커피 4500'),
    ]);

    // 입력창에 포커스가 남아 있으니 칩 줄이 뜬다 — 즐겨찾기가 먼저, 최근 입력에서는 빠진다.
    expect(chipLabels(tester), ['커피 4500', '점심 9000']);
    final star = find.widgetWithText(ActionChip, '커피 4500');
    expect(
      find.descendant(of: star, matching: find.byIcon(Icons.star_rounded)),
      findsOneWidget,
    );

    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(api.texts.last, '커피 4500', reason: '문장 즐겨찾기는 평소 경로로 보낸다');
    expect(expenses.saved, hasLength(2));
  }, variant: macOS);

  testWidgets('[아니요]면 다시 묻지 않는다', (tester) async {
    await pump(tester);
    await send(tester, '커피 4500');
    await tester.tap(find.text('아니요'));
    await tester.pumpAndSettle();
    expect(find.text(offer), findsNothing);

    await send(tester, '커피 4500');
    expect(find.text(offer), findsNothing);
    expect(await const FavoritesStore().favorites(), isEmpty);
  }, variant: macOS);

  testWidgets('두 번째 저장, 새 문장을 치기 시작하면 묻지 않거나 내린다', (tester) async {
    await pump(tester);
    await send(tester, '점심 9000');
    expect(find.textContaining('즐겨찾기로 둘까요'), findsNothing);

    await send(tester, '커피 4500');
    expect(find.text(offer), findsOneWidget);
    await tester.enterText(find.byType(TextField), '택');
    await tester.pumpAndSettle();
    expect(find.text(offer), findsNothing, reason: '치는 동안은 가린다');
    await send(tester, '택시 7000');
    expect(find.text(offer), findsNothing, reason: '새 문장을 보냈으면 답하지 않은 것');
  }, variant: macOS);

  testWidgets('오른쪽 클릭 → 즐겨찾기에서 빼기, 최근 입력 칩은 즐겨찾기에 둘 수 있다', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('점심 9000'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('즐겨찾기에 두기'));
    await tester.pumpAndSettle();
    expect(chipLabels(tester).first, '점심 9000');

    await tester.tap(
      find.widgetWithText(ActionChip, '점심 9000'),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('즐겨찾기에서 빼기'));
    await tester.pumpAndSettle();
    expect(await const FavoritesStore().favorites(), isEmpty);
    expect(chipLabels(tester), ['커피 4500', '점심 9000']);
    expect(
      find.descendant(
        of: find.byType(ActionChip),
        matching: find.byIcon(Icons.star_rounded),
      ),
      findsNothing,
    );
  }, variant: macOS);

  testWidgets('간편 입력 즐겨찾기 — 시트가 닫힌 뒤 묻고, 누르면 바로 저장·되돌리기', (tester) async {
    await pump(tester);
    const cafe = Favorite.quick(
      money: QuickMoneyKind.expense,
      categoryId: 'cafe',
      memo: '스타벅스',
      amount: 4500,
    );
    container.read(favoriteOfferProvider.notifier).show(cafe);
    await tester.pumpAndSettle();
    expect(find.text("'스타벅스 4,500원'을 즐겨찾기로 둘까요?"), findsOneWidget);
    await tester.tap(find.text('두기'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '스타벅스 4,500원'));
    await tester.pumpAndSettle();
    expect(expenses.saved.single, {
      'amount': 4500.0,
      'category': '카페',
      'merchant': '스타벅스',
    });
    expect(api.texts, isEmpty, reason: '서버를 거치지 않는다');
    expect(find.text(keepAll('스타벅스 4,500원을 기록했어요')), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(expenses.deleted, [1]);
  }, variant: macOS);

  testWidgets('묻는 줄에서 ↑ 로 [두기]에 가고 Enter 로 둔다', (tester) async {
    await pump(tester);
    await send(tester, '커피 4500');
    expect(find.text(offer), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(await const FavoritesStore().favorites(), [
      const Favorite.text('커피 4500'),
    ]);
  }, variant: macOS);

  testWidgets('학습을 끄면 묻지 않고 칩 줄에 즐겨찾기도 없다', (tester) async {
    await pump(
      tester,
      prefs: {
        'learning.favorites.enabled': false,
        FavoritesStore.favoritesKey: jsonEncode([
          {'t': '헬스 완료'},
        ]),
      },
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(chipLabels(tester), ['커피 4500', '점심 9000']);
    await tester.tap(find.text('점심 9000'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('고쳐서 입력'), findsOneWidget);
    expect(find.text('즐겨찾기에 두기'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await send(tester, '커피 4500');
    expect(find.text(offer), findsNothing);
  }, variant: macOS);

  testWidgets('간편 입력 즐겨찾기를 연달아 눌러도 한 번만 저장한다', (tester) async {
    await pump(
      tester,
      prefs: {
        FavoritesStore.favoritesKey: jsonEncode([
          {'k': 'expense', 'c': 'cafe', 'm': '스타벅스', 'a': 4500},
        ]),
      },
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(ActionChip, '스타벅스 4,500원');
    await tester.tap(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(expenses.saved, hasLength(1));
  }, variant: macOS);
}

/// 시간대 제안이 끼지 않게 — 기기 지출 기록은 비어 있다.
class _NoRecords extends SuggestionRecords {
  @override
  Future<List<PatternRecord>> expensesCreatedSince(DateTime from) async =>
      const [];
}

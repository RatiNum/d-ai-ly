// 간편 입력으로 들어가는 곳 — 가계부 탭의 수입·지출 등록 버튼(빈 내역 버튼 포함)과
// 모든 탭 입력바 왼쪽의 간편 입력 버튼. 입력바의 최근 입력 칩·입력창은 그대로 동작한다.
import 'dart:convert';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/expenses/widgets/quick_money_sheet.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/widgets/demo_stage.dart';
import 'package:daily_app/shared/quick/quick_kind_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Money extends ExpensesRepository {
  final saved = <Map<String, Object?>>[];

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
    saved.add({'amount': amount, 'category': category});
    return saved.length;
  }

  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async =>
      const [];
}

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
    return {'success': true, 'message': '처리했어요.', 'functions_called': []};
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
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async => [
    {
      'input_text': '커피 4500',
      'functions_json': jsonEncode([
        {
          'name': 'add_expense',
          'arguments': {'amount': 4500},
        },
      ]),
      'source': 'backend',
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
    },
  ];
}

late _Money _money;
late _Api _api;

Future<void> _pump(
  WidgetTester tester, {
  required String tab,
  Size size = const Size(420, 1400),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  _money = _Money();
  _api = _Api();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_money),
        expensesProvider.overrideWith((ref, m) async => []),
        incomesProvider.overrideWith((ref, m) async => []),
        budgetsProvider.overrideWith((ref) async => []),
        apiServiceProvider.overrideWithValue(_api),
        connectivityProvider.overrideWithValue(_Connected()),
        onDeviceLlmProvider.overrideWithValue(_NoModel()),
        interactionRepositoryProvider.overrideWithValue(_Log()),
      ],
      child: MaterialApp(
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
          body: tab == 'expenses'
              ? const ExpensesScreen()
              : const SizedBox.expand(),
          bottomNavigationBar: BottomInputBar(contextTab: tab),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(QuickMoneySheet))).pop();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('가계부 탭 — 등록 버튼 대신 입력바 + 가 지출로 열고, 칩으로 수입을 고른다', (tester) async {
    await _pump(tester, tab: 'expenses');
    // 수입·지출 등록 버튼은 입력바 + 하나로 모았다(11-26).
    expect(find.widgetWithText(FilledButton, '지출 등록'), findsNothing);
    expect(find.widgetWithText(FilledButton, '수입 등록'), findsNothing);
    await tester.tap(find.byTooltip('간편 입력'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickMoneySheet), findsOneWidget);
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(QuickKindBar),
        matching: find.widgetWithText(ChoiceChip, '수입'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디서 들어왔나요?')), findsOneWidget);
    await _close(tester);
  });

  testWidgets('빈 내역의 등록 버튼도 그 종류의 간편 입력을 연다', (tester) async {
    await _pump(tester, tab: 'expenses');
    // 수입 타일로 거르면 빈 내역 안내 아래에 '수입 등록'이 하나 더 뜬다.
    await tester.tap(find.text('수입').first);
    await tester.pumpAndSettle();
    final cta = find.widgetWithText(TextButton, '수입 등록');
    expect(cta, findsOneWidget);
    await tester.tap(cta);
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디서 들어왔나요?')), findsOneWidget);
  });

  testWidgets('입력바의 간편 입력 버튼은 홈·가계부 탭에서 지출로 열고, 기록까지 이어진다', (tester) async {
    await _pump(tester, tab: 'home');
    final button = find.byTooltip('간편 입력');
    expect(button, findsOneWidget);
    final hit = tester.getSize(
      find.ancestor(of: button, matching: find.byType(IconButton)),
    );
    expect(hit.width, greaterThanOrEqualTo(48));
    expect(hit.height, greaterThanOrEqualTo(48));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);

    await tester.tap(find.widgetWithText(InkWell, '카페'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+1천'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(_money.saved.single, {'amount': 1000.0, 'category': '카페'});
    expect(find.text(keepAll('카페 1,000원을 기록했어요')), findsOneWidget);
    expect(_api.texts, isEmpty, reason: '간편 입력은 서버를 거치지 않는다');
  });

  testWidgets('캘린더 탭에서는 일정으로 열고, 맨 위 칩으로 지출로 옮긴다', (tester) async {
    await _pump(tester, tab: 'calendar');
    await tester.tap(find.byTooltip('간편 입력'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('무슨 일정인가요?')), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '지출'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('무슨 일정인가요?')), findsNothing);
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
  });

  testWidgets('간편 입력 버튼이 있어도 입력창 칩과 Enter 뒤 초점은 그대로다', (tester) async {
    await _pump(tester, tab: 'home');
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('커피 4500'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '내일 3시 회의');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(_api.texts, ['내일 3시 회의']);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue, reason: '데스크톱은 보낸 뒤에도 입력창에 남는다');
    expect(find.byType(QuickMoneySheet), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('320dp·글자 200% 에서도 입력바가 넘치지 않는다', (tester) async {
    await _pump(tester, tab: 'home', size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('간편 입력').hitTestable(), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  testWidgets('시연 레이아웃 — 시트와 결과 스낵바는 누른 칸 안에만 뜬다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    _money = _Money();
    tester.view.physicalSize = const Size(863, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget pane(String name) => Scaffold(
      body: Center(child: Text(name)),
      bottomNavigationBar: Builder(
        builder: (context) => TextButton(
          onPressed: () => QuickMoneySheet.show(context),
          child: Text('$name 간편'),
        ),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [expensesRepositoryProvider.overrideWithValue(_money)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: DemoStage(panes: [pane('왼쪽'), pane('오른쪽')]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('왼쪽 간편'));
    await tester.pumpAndSettle();
    final sheet = tester.getRect(find.byType(QuickMoneySheet));
    expect(sheet.right, lessThanOrEqualTo(431));

    await tester.tap(find.widgetWithText(InkWell, '교통'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+1천'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    final snack = find.text(keepAll('교통 1,000원을 기록했어요'));
    expect(snack, findsOneWidget);
    expect(tester.getRect(snack).right, lessThanOrEqualTo(431));
    // 오른쪽 칸은 그대로 누를 수 있다.
    expect(find.text('오른쪽 간편').hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}

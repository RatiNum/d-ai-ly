// 입력바의 최근 입력 칩·이어 쓰기 — macOS 시연(마우스·키보드)에서 끝에서 끝까지.
//
// 빈 입력창을 누르면 다시 쓸 만한 지난 입력이 칩으로 뜨고, 누르면 평소 경로로 바로
// 저장된다(되돌리기 그대로). 오른쪽 클릭으로 고쳐 쓰거나 숨기고, 치는 중에는 이어 쓸
// 문장 하나를 보여 Tab·→ 로 받는다. 한글 조합 중에는 키를 가로채지 않는다.
import 'dart:convert';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/data/input_suggestions.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/input/widgets/input_suggestions_tile.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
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
          'arguments': {'amount': amount, 'merchant': text.split(' ').first},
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

/// 메모리 속 상호작용 기록 — 제출이 남긴 기록도 다음 제안에 들어간다.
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

class _FakeExpenses extends ExpensesRepository {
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
    saved.add({'amount': amount, 'merchant': merchant});
    return saved.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deleted.add(id);
}

Map<String, Object?> _row(String text, String name, {int daysAgo = 0}) => {
  'input_text': text,
  'functions_json': jsonEncode([
    {
      'name': name,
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
  late _FakeExpenses expenses;

  Future<void> pump(
    WidgetTester tester, {
    String tab = 'home',
    Map<String, Object> prefs = const {},
    ThemeData? theme,
    Widget body = const SizedBox.expand(),
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    api = _Api();
    expenses = _FakeExpenses();
    final log = _Log([
      _row('헬스 완료', 'complete_task'),
      _row('커피 4500', 'add_expense'),
      _row('어제 커피 4500', 'add_expense', daysAgo: 1),
      _row('점심 9000', 'add_expense', daysAgo: 3),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(log),
          expensesRepositoryProvider.overrideWithValue(expenses),
        ],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: Scaffold(
            body: body,
            bottomNavigationBar: BottomInputBar(contextTab: tab),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> focusField(WidgetTester tester) async {
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
  }

  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('빈 입력창을 누르기 전에는 칩이 없고, 누르면 다시 쓸 만한 입력이 뜬다', (tester) async {
    await pump(tester);
    expect(find.text('커피 4500'), findsNothing);

    await focusField(tester);
    expect(find.text('커피 4500'), findsOneWidget, reason: '어제 것과 합쳐 하나');
    expect(find.text('헬스 완료'), findsOneWidget);
    expect(find.text('점심 9000'), findsOneWidget);
  }, variant: macOS);

  testWidgets('가계부 탭은 지출 입력이 먼저다', (tester) async {
    await pump(tester, tab: 'expenses');
    await focusField(tester);
    final chips = tester.widgetList<ActionChip>(find.byType(ActionChip));
    final labels = [
      for (final c in chips) ((c.label as ConstrainedBox).child! as Text).data,
    ];
    expect(labels.first, '커피 4500');
    expect(labels.last, '헬스 완료');
  }, variant: macOS);

  testWidgets('칩을 누르면 바로 보내 저장하고, 되돌리기가 남는다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.tap(find.text('점심 9000'));
    await tester.pumpAndSettle();

    expect(api.texts, ['점심 9000']);
    expect(expenses.saved.single['amount'], 9000);
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(expenses.deleted, [1]);
  }, variant: macOS);

  testWidgets('오른쪽 클릭 → 고쳐서 입력은 입력창에 넣기만 하고 보내지 않는다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.tap(find.text('커피 4500'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('고쳐서 입력'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '커피 4500',
    );
    expect(api.texts, isEmpty);
  }, variant: macOS);

  testWidgets('오른쪽 클릭 → 이 제안 숨기기는 칩을 없애고 기기에 기억한다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.tap(find.text('헬스 완료'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 제안 숨기기'));
    await tester.pumpAndSettle();

    await focusField(tester);
    expect(find.text('헬스 완료'), findsNothing);
    expect(find.text('커피 4500'), findsOneWidget);
    expect(await const InputSuggestionStore().hidden(), {
      suggestionKey('헬스 완료'),
    });
  }, variant: macOS);

  testWidgets('치는 중에는 이어 쓸 문장 하나 — Tab 으로 채우고 보내지는 않는다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.enterText(find.byType(TextField), '커');
    await tester.pumpAndSettle();
    expect(find.text('커피 4500'), findsOneWidget);
    expect(find.text('점심 9000'), findsNothing, reason: '이어 쓰기 줄은 하나만');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '커피 4500');
    expect(field.focusNode!.hasFocus, isTrue, reason: 'Tab 이 포커스를 옮기지 않는다');
    expect(api.texts, isEmpty);
  }, variant: macOS);

  testWidgets('Enter 로 보낸 뒤에도 입력창에 남아 최근 입력 칩이 다시 뜬다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.enterText(find.byType(TextField), '점심 9000');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(api.texts, ['점심 9000']);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.text, isEmpty);
    // 저장 직후에는 고치기 칩이 먼저, 그 시간이 지나면 최근 입력 칩이 돌아온다.
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('커피 4500'), findsOneWidget);
  }, variant: macOS);

  testWidgets('끝에서 → 로 받고, Esc 로 닫으면 그 글자에서는 다시 뜨지 않는다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.enterText(find.byType(TextField), '점');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('점심 9000'), findsNothing);

    await tester.enterText(find.byType(TextField), '점심');
    await tester.pumpAndSettle();
    expect(find.text('점심 9000'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '점심 9000',
    );
  }, variant: macOS);

  testWidgets('한글 조합 중에는 Tab 을 가로채지 않는다', (tester) async {
    await pump(tester);
    await focusField(tester);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '커',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '커',
    );
  }, variant: macOS);

  testWidgets('빈 입력창에서 ↑ 로 칩에 가고 Enter 로 보낸다', (tester) async {
    await pump(tester);
    await focusField(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'firstSuggestion');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // 첫 칸은 가장 자주 쓴 입력(어제 것과 합쳐 두 번).
    expect(api.texts, ['커피 4500']);
  }, variant: macOS);

  testWidgets('설정에서 끄면 칩도 이어 쓰기도 없다', (tester) async {
    await pump(tester, prefs: {'input_suggestions': false});
    await focusField(tester);
    expect(find.byType(ActionChip), findsNothing);
    await tester.enterText(find.byType(TextField), '커');
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNothing);
  }, variant: macOS);

  testWidgets('설정 > 최근 입력 제안은 기본 켜짐이고, 끄면 입력바 칩이 바로 사라진다', (tester) async {
    // 설정 화면의 그 줄을 입력바와 같은 화면에 띄운다(같은 provider).
    await pump(tester, body: const InputSuggestionsTile());
    await tester.pumpAndSettle();
    await focusField(tester);
    expect(find.text('커피 4500'), findsOneWidget);

    final tile = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool('input_suggestions'),
      isFalse,
    );
    await focusField(tester);
    expect(find.text('커피 4500'), findsNothing);
  }, variant: macOS);

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '좁은 칸·큰 글씨에서도 칩 줄이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 700);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(
            tester,
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
          );
          await focusField(tester);
          expect(find.text('커피 4500'), findsOneWidget);
          await tester.enterText(find.byType(TextField), '커');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
        variant: macOS,
      );
    }
  }
}

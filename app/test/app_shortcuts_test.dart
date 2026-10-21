// 앱 셸 단축키 — macOS 는 ⌘, 그 밖은 Ctrl. 입력창 안에서도 동작하고, 잠금 덮개·시트가
// 위에 있으면 동작하지 않는다. 잠금을 풀거나 입력창 밖을 눌러도 계속 동작한다.
import 'dart:async';

import 'package:daily_app/app.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/app_lock_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/quick_money_sheet.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/search/presentation/search_screen.dart';
import 'package:daily_app/features/settings/presentation/settings_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/shortcuts/app_shortcuts.dart';
import 'package:daily_app/shared/widgets/demo_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Money extends ExpensesRepository {
  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => const [];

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
  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => {'success': true, 'message': '', 'functions_called': []};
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
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async => [];
}

class _Lock extends AppLockService {
  _Lock({this.enabled = true});

  final bool enabled;
  Completer<bool>? pending;

  @override
  bool get isSupported => true;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> setSecureFlag(bool value) async {}

  @override
  Future<bool> authenticate(String reason) {
    pending = Completer<bool>();
    return pending!.future;
  }
}

const _screens = [
  Center(child: Text('홈 화면')),
  Center(child: Text('목표 화면')),
  Center(child: Text('캘린더 화면')),
  Center(child: Text('가계부 화면')),
];

/// 탭 화면만 바꿔 끼운 진짜 셸(입력바는 진짜). [lock] 이 있으면 잠금 게이트 아래에 둔다.
Future<void> _pumpShell(WidgetTester tester, {AppLockService? lock}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        expensesRepositoryProvider.overrideWithValue(_Money()),
        apiServiceProvider.overrideWithValue(_Api()),
        connectivityProvider.overrideWithValue(_Connected()),
        onDeviceLlmProvider.overrideWithValue(_NoModel()),
        interactionRepositoryProvider.overrideWithValue(_Log()),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: lock == null
            ? null
            : (context, child) => AppLockGate(service: lock, child: child!),
        home: const AppShell(screens: _screens),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// ⌘(macOS) 또는 Ctrl 과 함께 [key] 를 누른다.
Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool command = true,
}) async {
  final modifier = command
      ? LogicalKeyboardKey.metaLeft
      : LogicalKeyboardKey.controlLeft;
  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
}

int _tab(WidgetTester tester) => tester
    .widget<IndexedStack>(
      find.descendant(
        of: find.byType(AppShell),
        matching: find.byType(IndexedStack),
      ),
    )
    .index!;

/// 입력바의 입력창.
Finder get _inputField => find.descendant(
  of: find.byType(BottomInputBar),
  matching: find.byType(TextField),
);

void main() {
  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('⌘1–⌘4 는 탭을 옮기고 탭바 툴팁에 단축키가 보인다', (tester) async {
    await _pumpShell(tester);
    expect(_tab(tester), 0);
    expect(find.byTooltip('목표 (⌘2)'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.digit2);
    expect(_tab(tester), 1);
    await _press(tester, LogicalKeyboardKey.digit4);
    expect(_tab(tester), 3);
    await _press(tester, LogicalKeyboardKey.digit3);
    expect(_tab(tester), 2);
    await _press(tester, LogicalKeyboardKey.digit1);
    expect(_tab(tester), 0);
  }, variant: mac);

  testWidgets('⌘K·⌘F 는 검색을, ⌘, 는 설정을 연다', (tester) async {
    await _pumpShell(tester);
    await _press(tester, LogicalKeyboardKey.keyK);
    expect(find.byType(SearchScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(SearchScreen))).pop();
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.keyF);
    expect(find.byType(SearchScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(SearchScreen))).pop();
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.comma);
    expect(find.byType(SettingsScreen), findsOneWidget);
  }, variant: mac);

  testWidgets('⌘N 은 간편 입력을 지출로 열고, 열린 동안 단축키가 겹쳐 열리지 않는다', (tester) async {
    await _pumpShell(tester);
    await _press(tester, LogicalKeyboardKey.keyN);
    expect(find.byType(QuickMoneySheet), findsOneWidget);
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);

    // 시트 위에서는 셸 단축키가 닿지 않는다.
    await _press(tester, LogicalKeyboardKey.keyK);
    expect(find.byType(SearchScreen), findsNothing);
    await _press(tester, LogicalKeyboardKey.digit2);
    expect(_tab(tester), 0);

    // 시트를 닫으면 다시 동작한다.
    Navigator.of(tester.element(find.byType(QuickMoneySheet))).pop();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.digit2);
    expect(_tab(tester), 1);
  }, variant: mac);

  testWidgets('⌘L 은 입력창에 초점을 주고, 입력창 안에서도 단축키가 글자를 치지 않고 동작한다', (tester) async {
    await _pumpShell(tester);
    final field = _inputField;
    expect(field, findsOneWidget);
    EditableText editable() => tester.widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    expect(editable().focusNode.hasFocus, isFalse);

    await _press(tester, LogicalKeyboardKey.keyL);
    expect(editable().focusNode.hasFocus, isTrue);

    await tester.enterText(field, '커피');
    await _press(tester, LogicalKeyboardKey.digit3);
    expect(_tab(tester), 2);
    expect(editable().focusNode.hasFocus, isTrue, reason: '탭을 옮겨도 입력은 이어 간다');
    await _press(tester, LogicalKeyboardKey.keyK);
    expect(find.byType(SearchScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(SearchScreen))).pop();
    await tester.pumpAndSettle();
    expect(editable().controller.text, '커피');
  }, variant: mac);

  testWidgets('입력창 밖을 눌러 초점이 풀려도 단축키는 계속 동작한다', (tester) async {
    await _pumpShell(tester);
    await tester.tap(_inputField);
    await tester.pump();
    // 데스크톱은 입력창 밖을 누르면 입력창이 초점을 놓는다.
    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    final editable = tester.widget<EditableText>(
      find.descendant(of: _inputField, matching: find.byType(EditableText)),
    );
    expect(editable.focusNode.hasFocus, isFalse);
    await _press(tester, LogicalKeyboardKey.digit2);
    expect(_tab(tester), 1);
  }, variant: mac);

  testWidgets('⌘/ 는 단축키 도움말을 띄운다', (tester) async {
    await _pumpShell(tester);
    await _press(tester, LogicalKeyboardKey.slash);
    expect(find.byType(ShortcutHelpSheet), findsOneWidget);
    expect(find.text('단축키'), findsOneWidget);
    expect(find.text('⌘K'), findsOneWidget);
    expect(find.text('⌘F'), findsOneWidget);
    expect(find.text('⌘N'), findsOneWidget);
    expect(find.text('⌘L'), findsOneWidget);
    for (final n in ['1', '2', '3', '4']) {
      expect(find.text('⌘$n'), findsOneWidget);
    }
    expect(find.text('⌘,'), findsOneWidget);
    expect(find.text('⌘/'), findsOneWidget);
    expect(
      find.text(keepAll('가계부 내역이나 할 일을 오른쪽 클릭하면 수정·삭제 같은 메뉴가 떠요.')),
      findsOneWidget,
    );
  }, variant: mac);

  testWidgets('Windows 는 Ctrl 조합이고 ⌘(Win) 조합은 무시한다', (tester) async {
    await _pumpShell(tester);
    expect(find.byTooltip('목표 (Ctrl+2)'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.digit2, command: false);
    expect(_tab(tester), 1);
    await _press(tester, LogicalKeyboardKey.digit3);
    expect(_tab(tester), 1);
    await _press(tester, LogicalKeyboardKey.keyK, command: false);
    expect(find.byType(SearchScreen), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('macOS 에서는 Ctrl 조합에 반응하지 않는다', (tester) async {
    await _pumpShell(tester);
    await _press(tester, LogicalKeyboardKey.digit2, command: false);
    expect(_tab(tester), 0);
    await _press(tester, LogicalKeyboardKey.keyK, command: false);
    expect(find.byType(SearchScreen), findsNothing);
  }, variant: mac);

  testWidgets('휴대폰 툴팁에는 단축키를 붙이지 않는다', (tester) async {
    await _pumpShell(tester);
    expect(find.byTooltip('목표'), findsOneWidget);
    expect(find.byTooltip('간편 입력'), findsOneWidget);
  });

  testWidgets('잠금 화면이 덮여 있으면 동작하지 않고, 풀면 누르지 않아도 바로 동작한다', (tester) async {
    final lock = _Lock();
    await _pumpShell(tester, lock: lock);
    expect(find.text(keepAll('앱이 잠겨 있어요')), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.digit2);
    await _press(tester, LogicalKeyboardKey.keyK);
    await _press(tester, LogicalKeyboardKey.keyN);
    expect(_tab(tester), 0);
    expect(find.byType(SearchScreen), findsNothing);
    expect(find.byType(QuickMoneySheet), findsNothing);

    lock.pending!.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(keepAll('앱이 잠겨 있어요')), findsNothing);
    await _press(tester, LogicalKeyboardKey.digit2);
    expect(_tab(tester), 1);
  }, variant: mac);

  testWidgets('시연 레이아웃에서는 마지막으로 누른 칸이 단축키를 받는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expensesRepositoryProvider.overrideWithValue(_Money()),
          apiServiceProvider.overrideWithValue(_Api()),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(_Log()),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DemoStage(
            panes: [
              AppShell(screens: _screens),
              AppShell(initialIndex: 2, screens: _screens),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    int tabOf(int pane) => tester
        .widgetList<IndexedStack>(
          find.descendant(
            of: find.byType(AppShell).at(pane),
            matching: find.byType(IndexedStack),
          ),
        )
        .single
        .index!;

    // 처음에는 맨 왼쪽 칸이 받는다.
    await _press(tester, LogicalKeyboardKey.digit2);
    expect((tabOf(0), tabOf(1)), (1, 2));

    // 오른쪽 칸 본문을 누르면 그 칸이 받는다.
    await tester.tap(find.text('캘린더 화면').last);
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.digit4);
    expect((tabOf(0), tabOf(1)), (1, 3));
    await _press(tester, LogicalKeyboardKey.keyK);
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(SearchScreen)).dx,
      greaterThan(430),
      reason: '검색은 그 칸 안에 뜬다',
    );
  }, variant: mac);

  testWidgets('잠금이 꺼져 있으면 시작 덮개가 걷힌 뒤 바로 동작한다', (tester) async {
    await _pumpShell(tester, lock: _Lock(enabled: false));
    await _press(tester, LogicalKeyboardKey.digit2);
    expect(_tab(tester), 1);
  }, variant: mac);

  testWidgets('단축키 도움말 — 320dp·글자 200%·두 팔레트·밝음/어둠에서 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final palette in ThemePalette.values) {
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(body: ShortcutHelpSheet()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$palette dark=$dark');
        expect(find.text('⌘K'), findsOneWidget);
        // 좁으면 글쇠가 이름 아래 줄로 내려간다.
        expect(
          tester.getTopLeft(find.text('⌘N')).dy,
          greaterThan(
            tester.getBottomLeft(find.text(keepAll('간편 입력 (지출)'))).dy,
          ),
        );
      }
    }
  }, variant: mac);
}

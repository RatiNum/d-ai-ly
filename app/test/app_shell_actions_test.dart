// 앱 셸이 앱 밖에서 온 동작(알림 버튼·바로가기)을 받아 탭을 바꾸고 시트를 열고,
// 문장은 입력바의 평소 경로로 보낸다. 셸보다 먼저 온 동작도 첫 프레임 뒤에 받는다.
import 'package:daily_app/app.dart';
import 'package:daily_app/core/launch/app_actions.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/calendar/widgets/quick_event_sheet.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/widgets/quick_money_sheet.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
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
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      const [];
}

class _Money extends ExpensesRepository {
  final saved = <double>[];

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
    saved.add(amount);
    return saved.length;
  }

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];
}

class _Goals extends GoalsRepository {
  int reads = 0;

  @override
  Future<List<Map<String, dynamic>>> getActiveGoals() async {
    reads++;
    return const [];
  }
}

void main() {
  late _Api api;
  late _Money money;
  late _Goals goals;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppActionBus.instance.debugReset();
    api = _Api();
    money = _Money();
    goals = _Goals();
  });

  tearDown(() => AppActionBus.instance.debugReset());

  Future<ProviderContainer> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(_Log()),
          expensesRepositoryProvider.overrideWithValue(money),
          goalsRepositoryProvider.overrideWithValue(goals),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const AppShell(
            screens: [
              Center(child: Text('홈 화면')),
              Center(child: Text('목표 화면')),
              Center(child: Text('캘린더 화면')),
              Center(child: Text('가계부 화면')),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
      listen: false,
    );
  }

  int selectedTab(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('탭 열기 동작은 그 탭으로 옮긴다', (tester) async {
    await pump(tester);
    expect(selectedTab(tester), 0);

    AppActionBus.instance.dispatch(OpenTab.calendar);
    await tester.pumpAndSettle();
    expect(selectedTab(tester), 2);
    expect(AppActionBus.instance.pending, isEmpty);
  });

  testWidgets('셸이 뜨기 전에 온 동작도 첫 프레임 뒤에 받는다(알림으로 켜진 앱)', (tester) async {
    AppActionBus.instance.dispatch(OpenTab.expenses);
    await pump(tester);
    expect(selectedTab(tester), 3);
    expect(AppActionBus.instance.pending, isEmpty);
  });

  testWidgets('문장 보내기는 입력바의 평소 경로로 가서 저장하고 되돌리기를 남긴다', (tester) async {
    await pump(tester);
    AppActionBus.instance.submitText('커피 4500');
    await tester.pumpAndSettle();

    expect(api.texts, ['커피 4500']);
    expect(money.saved, [4500]);
    expect(find.text('되돌리기'), findsOneWidget);
    expect(AppActionBus.instance.pending, isEmpty);
  });

  testWidgets('잇달아 온 문장은 차례로 보낸다', (tester) async {
    await pump(tester);
    AppActionBus.instance.submitText('커피 4500');
    AppActionBus.instance.submitText('점심 9000');
    await tester.pumpAndSettle();
    expect(api.texts, ['커피 4500', '점심 9000']);
    expect(money.saved, [4500, 9000]);
  });

  testWidgets('간편 입력 열기는 시트를 띄운다', (tester) async {
    await pump(tester);
    AppActionBus.instance.dispatch(const OpenQuickMoney());
    await tester.pumpAndSettle();
    expect(find.byType(QuickMoneySheet), findsOneWidget);
    expect(find.text(keepAll('어디에 썼나요?')), findsOneWidget);
  });

  testWidgets('분류를 아는 간편 입력 열기(홈 위젯 버튼)는 그 분류의 금액 단계로 연다', (tester) async {
    await pump(tester);
    AppActionBus.instance.dispatch(const OpenQuickMoney(category: '카페'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickMoneySheet), findsOneWidget);
    expect(find.text(keepAll('어디에 썼나요?')), findsNothing);
    expect(find.byTooltip('분류 다시 고르기'), findsOneWidget);
    expect(find.text('카페'), findsOneWidget);
  });

  testWidgets('일정 간편 입력 열기(아이콘 바로가기)는 일정 시트를 띄운다', (tester) async {
    await pump(tester);
    AppActionBus.instance.dispatch(const OpenQuickEvent());
    await tester.pumpAndSettle();
    expect(find.byType(QuickEventSheet), findsOneWidget);
  });

  testWidgets('할 일 갱신 동작은 목표·할 일을 다시 읽는다', (tester) async {
    final container = await pump(tester);
    await container.read(activeGoalsProvider.future);
    expect(goals.reads, 1);

    AppActionBus.instance.dispatch(const RefreshTasks());
    await tester.pumpAndSettle();
    await container.read(activeGoalsProvider.future);
    expect(goals.reads, 2);
  });
}

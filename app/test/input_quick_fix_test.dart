// 저장 직후 고치기 칩 — 입력바 끝에서 끝까지(macOS 마우스·키보드).
//
// '커피 4500'을 보내면 오늘·카페로 저장되고, 몇 초 동안 [어제로] [분류: 카페] 칩이 뜬다.
// 누르면 저장한 행을 그 자리에서 바꾸고 확인 스낵바를 띄운다. 날짜를 말한 문장에는
// 날짜 칩이 없다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  _Api(this.replies);

  final Map<String, Map<String, dynamic>> replies;

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => {
    'success': true,
    'message': '처리했어요.',
    'functions_called': [?replies[text]],
  };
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

class _Expenses extends ExpensesRepository {
  final rows = <int, Map<String, Object?>>{};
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
    final id = rows.length + 1;
    rows[id] = {
      'amount': amount,
      'category': category,
      'date': date ?? todayYmd(),
    };
    return id;
  }

  @override
  Future<void> updateExpense(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? merchant,
    bool clearMerchant = false,
    String? date,
  }) async {
    final row = rows[id]!;
    if (date != null) row['date'] = date;
    if (clearCategory) row['category'] = null;
    if (category != null) row['category'] = category;
  }

  @override
  Future<void> deleteExpense(int id) async {
    deleted.add(id);
    rows.remove(id);
  }

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async => [
    {'category': '경조사'},
  ];
}

class _Calendar extends CalendarRepository {
  final rows = <int, Map<String, Object?>>{};

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    final id = rows.length + 1;
    rows[id] = {'title': title, 'date': date, 'time': time};
    return id;
  }

  @override
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async {
    if (date != null) rows[id]!['date'] = date;
  }
}

const _coffee = {
  'name': 'add_expense',
  'arguments': {'amount': 4500, 'merchant': '커피', 'category': '카페'},
};

String _day(int offset) {
  final n = DateTime.now();
  return ymd(DateTime(n.year, n.month, n.day + offset));
}

void main() {
  late _Expenses expenses;
  late _Calendar calendar;
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  Future<void> pump(WidgetTester tester, {ThemeData? theme}) async {
    SharedPreferences.setMockInitialValues({'input_suggestions': false});
    expenses = _Expenses();
    calendar = _Calendar();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(
            _Api({
              '커피 4500': _coffee,
              '어제 커피 4500': _coffee,
              '3시 회의': {
                'name': 'add_calendar',
                'arguments': {'title': '회의', 'time': '15:00'},
              },
              '내일 3시 회의': {
                'name': 'add_calendar',
                'arguments': {'title': '회의', 'time': '15:00'},
              },
            }),
          ),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          expensesRepositoryProvider.overrideWithValue(expenses),
          calendarRepositoryProvider.overrideWithValue(calendar),
        ],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const Scaffold(bottomNavigationBar: BottomInputBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(); // 글자가 생겨야 마이크 자리가 보내기로 바뀐다
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    // 칩은 몇 초 뒤 내려간다 — 그 타이머를 넘기지 않게 짧게만 흘린다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('짧은 지출 뒤 [어제로] — 그 행의 날짜를 옮기고, 칩은 [오늘로]로 바뀐다', (tester) async {
    await pump(tester);
    await submit(tester, '커피 4500');
    expect(expenses.rows[1]!['date'], _day(0));
    expect(find.text('어제로'), findsOneWidget);
    expect(find.text('분류: 카페'), findsOneWidget);

    await tapAndSettle(tester, find.text('어제로'));
    expect(expenses.rows[1]!['date'], _day(-1));
    expect(find.text(keepAll('어제로 옮겼어요')), findsOneWidget);
    expect(find.text('오늘로'), findsOneWidget);
    // 새 행을 만들지 않는다.
    expect(expenses.rows, hasLength(1));
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('[분류: 카페] 를 누르면 분류 메뉴 — 고르면 그 행의 분류가 바뀐다', (tester) async {
    await pump(tester);
    await submit(tester, '커피 4500');
    await tapAndSettle(tester, find.text('분류: 카페'));
    // 아는 분류 + 이번 달에 쓴 분류 + 기타.
    expect(find.text('식비'), findsOneWidget);
    expect(find.text('경조사'), findsOneWidget);
    expect(find.text('기타'), findsOneWidget);
    await tapAndSettle(tester, find.text('식비'));

    expect(expenses.rows[1]!['category'], '식비');
    expect(find.text(keepAll('분류를 식비로 바꿨어요')), findsOneWidget);
    expect(find.text('분류: 식비'), findsOneWidget);
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('날짜를 말한 지출은 날짜 칩 없이 분류 칩만', (tester) async {
    await pump(tester);
    await submit(tester, '어제 커피 4500');
    expect(find.text('분류: 카페'), findsOneWidget);
    expect(find.text('오늘로'), findsNothing);
    expect(find.text('어제로'), findsNothing);
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('날짜 말 없는 일정 뒤 [내일로], 날짜를 말한 일정은 칩이 없다', (tester) async {
    await pump(tester);
    await submit(tester, '3시 회의');
    expect(calendar.rows[1]!['date'], _day(0));
    await tapAndSettle(tester, find.text('내일로'));
    expect(calendar.rows[1]!['date'], _day(1));
    expect(find.text(keepAll('내일로 옮겼어요')), findsOneWidget);
    await tester.pumpAndSettle();

    await submit(tester, '내일 3시 회의');
    expect(find.text('오늘로'), findsNothing);
    expect(find.text('내일로'), findsNothing);
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('칩은 몇 초 뒤 내려가고, 새 문장을 치기 시작해도 내려간다', (tester) async {
    await pump(tester);
    await submit(tester, '커피 4500');
    expect(find.text('어제로'), findsOneWidget);
    await tester.pump(quickFixShown + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('어제로'), findsNothing);

    await submit(tester, '커피 4500');
    expect(find.text('어제로'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '점');
    await tester.pump();
    expect(find.text('어제로'), findsNothing);
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('결과 스낵바의 되돌리기는 그 행을 지우고 고치기 칩도 내린다', (tester) async {
    await pump(tester);
    await submit(tester, '커피 4500');
    expect(find.text('어제로'), findsOneWidget);
    await tapAndSettle(tester, find.text('되돌리기'));
    expect(expenses.deleted, [1]);
    expect(find.text('어제로'), findsNothing);
    await tester.pumpAndSettle();
  }, variant: macOS);

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '좁은 칸·큰 글씨에서도 고치기 칩이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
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
          await submit(tester, '커피 4500');
          expect(find.text('어제로'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
        },
        variant: macOS,
      );
    }
  }
}

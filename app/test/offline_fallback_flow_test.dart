// 온디바이스 강등 **흐름 전체** 검증.
//
// 그동안은 분류 함수(isBackendUnreachable)만 테스트돼 있었고, "실제로 강등이
// 일어나 로컬에 반영되는가 / 실패해도 입력이 남는가"는 백엔드를 죽여놓고 손으로
// 보는 수밖에 없었다. 협력자 3종(api·connectivity·온디바이스)을 provider 로 빼면서
// 이 흐름을 자동으로 돌릴 수 있게 됐다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 지정한 예외만 던지는 백엔드.
class _FailingApi extends ApiService {
  _FailingApi(this.error);

  final DioException error;

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => throw error;
}

class _Connected extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

/// 모델 미탑재 상황 — 빈 목록을 돌려 체인이 규칙 파서로 넘어가게 한다.
class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _FakeExpenses extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];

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
    expenses.add({'amount': amount, 'merchant': merchant, 'date': date});
    return expenses.length;
  }
}

DioException _status(int code) => DioException(
  requestOptions: RequestOptions(path: '/parse'),
  type: DioExceptionType.badResponse,
  response: Response(
    requestOptions: RequestOptions(path: '/parse'),
    statusCode: code,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeExpenses expenses;

  Future<void> pump(WidgetTester tester, DioException error) async {
    SharedPreferences.setMockInitialValues({});
    expenses = _FakeExpenses();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(_FailingApi(error)),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          expensesRepositoryProvider.overrideWithValue(expenses),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('ko'),
          home: Scaffold(bottomNavigationBar: BottomInputBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(); // 글자가 생겨야 마이크 자리가 보내기로 바뀐다
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
  }

  testWidgets('5xx → 온디바이스로 강등해 로컬에 반영하고 입력을 비운다', (tester) async {
    await pump(tester, _status(503));
    await submit(tester, '스타벅스에서 4500원 썼어');

    expect(expenses.expenses, hasLength(1), reason: '강등 경로가 실제로 저장까지 갔어야 한다');
    expect(expenses.expenses.single['amount'], 4500);
    expect(
      find.textContaining(keepAll('서버에 닿지 못해 기기에서 처리했어요.')),
      findsOneWidget,
      reason: '오프라인과 서버 장애는 사용자에게 다른 상황이다',
    );
    // 저장한 값의 문장이 먼저, 기기에서 처리했다는 사실은 둘째 줄.
    expect(
      find.textContaining(keepAll('4,500원 지출을 기록했어요\n서버에 닿지 못해 기기에서 처리했어요.')),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('429(한도 소진)도 강등 대상이다', (tester) async {
    await pump(tester, _status(429));
    await submit(tester, '스타벅스에서 4500원 썼어');
    expect(expenses.expenses, hasLength(1));
  });

  testWidgets('타임아웃(Railway 콜드)도 강등 대상이다', (tester) async {
    await pump(
      tester,
      DioException(
        requestOptions: RequestOptions(path: '/parse'),
        type: DioExceptionType.receiveTimeout,
      ),
    );
    await submit(tester, '스타벅스에서 4500원 썼어');
    expect(expenses.expenses, hasLength(1));
  });

  testWidgets('401 은 강등하지 않는다 — 키 오류를 오프라인으로 위장하면 원인이 묻힌다', (tester) async {
    await pump(tester, _status(401));
    await submit(tester, '스타벅스에서 4500원 썼어');

    expect(expenses.expenses, isEmpty, reason: '설정 오류인데 조용히 처리하면 안 된다');
    expect(find.textContaining(keepAll('서버에 닿지 못해 기기에서 처리했어요.')), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '스타벅스에서 4500원 썼어',
      reason: '실패했는데 문장까지 사라지면 다시 타이핑해야 한다',
    );
  });

  testWidgets('강등했는데 체인이 빈손이면 입력을 남긴다', (tester) async {
    await pump(tester, _status(503));
    // 금액도 일정도 없는 문장 — 규칙 파서도 아무것도 못 낸다.
    await submit(tester, '오늘 날씨 진짜 좋다');

    expect(expenses.expenses, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '오늘 날씨 진짜 좋다',
    );
  });
}

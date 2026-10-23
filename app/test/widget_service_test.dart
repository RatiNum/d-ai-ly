// 홈스크린 위젯 갱신 — 앱 시작처럼 잇달아 불러도 한 번만, 보낼 값이 같으면 플랫폼
// 호출 없이 넘어간다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/widget_service.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('home_widget');
  final calls = <MethodCall>[];

  int broadcasts() => calls.where((c) => c.method == 'updateWidget').length;
  int saves() => calls.where((c) => c.method == 'saveWidgetData').length;

  /// 이번에 저장한 위젯 데이터(키 → 값).
  Map<String, Object?> saved() => {
    for (final c in calls.where((c) => c.method == 'saveWidgetData'))
      (c.arguments as Map)['id'] as String: (c.arguments as Map)['data'],
  };

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });
    WidgetService.debugReset();
    WidgetService.debugSupportedOverride = true;
  });

  tearDown(() {
    WidgetService.debugSupportedOverride = null;
    WidgetService.debugReset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('잇달아 부르면(앱 시작) 한 번만 갱신한다', () async {
    await Future.wait([for (var i = 0; i < 4; i++) WidgetService.update()]);
    expect(broadcasts(), 1);
    // 요약 9개 + 간편 입력 버튼 4칸 × (문구·설명·주소).
    expect(saves(), 9 + 4 * 3);
  });

  test('보낼 값이 같으면 다시 보내지 않고, 바뀌면 바뀐 키만 보낸다', () async {
    await WidgetService.update();
    calls.clear();

    await WidgetService.update();
    expect(calls, isEmpty, reason: '바뀐 것이 없다');

    await ExpensesRepository().insertExpense(amount: 12000, date: todayYmd());
    await WidgetService.update();
    expect(broadcasts(), 1);
    expect(saved().keys, ['widget_money_value'], reason: '예산이 없어 금액만 바뀐다');
    expect(saved()['widget_money_value'], contains('12,000'));
  });

  test('아래 줄 버튼에 간편 입력에 보이는 지출 분류 앞의 셋과 더보기를 쓴다', () async {
    await WidgetService.update();
    expect(saved()['widget_quick0_text'], '🍚 식비');
    expect(saved()['widget_quick1_text'], '☕ 카페');
    expect(saved()['widget_quick2_text'], '🍦 간식');
    expect(saved()['widget_quick3_text'], '더보기');
    expect(Uri.parse(saved()['widget_quick0_uri'] as String).queryParameters, {
      'kind': 'expense',
      'category': '식비',
    });

    // 간편 입력의 분류 편집으로 보이는 분류·순서를 바꾸면 그 순서를 따른다.
    SharedPreferences.setMockInitialValues({
      'quick_expense_categories': ['taxi', 'cafe', 'other', 'meal'],
    });
    calls.clear();
    await WidgetService.update();
    expect(broadcasts(), 1);
    expect(saved()['widget_quick0_text'], '🚕 택시');
    expect(saved()['widget_quick2_text'], '💸 기타');
    expect(
      saved().containsKey('widget_quick1_text'),
      isFalse,
      reason: '카페 그대로',
    );
    expect(Uri.parse(saved()['widget_quick2_uri'] as String).queryParameters, {
      'kind': 'expense',
      'category': 'other',
    });
  });

  test('Android 가 아니면 아무것도 하지 않는다', () async {
    WidgetService.debugSupportedOverride = false;
    await WidgetService.update();
    expect(calls, isEmpty);
  });
}

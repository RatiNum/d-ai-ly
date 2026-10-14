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
    expect(saves(), 9);
  });

  test('보낼 값이 같으면 다시 보내지 않고, 바뀌면 보낸다', () async {
    await WidgetService.update();
    calls.clear();

    await WidgetService.update();
    expect(calls, isEmpty, reason: '바뀐 것이 없다');

    await ExpensesRepository().insertExpense(amount: 12000, date: todayYmd());
    await WidgetService.update();
    expect(broadcasts(), 1);
    final money = calls.firstWhere(
      (c) =>
          c.method == 'saveWidgetData' &&
          (c.arguments as Map)['id'] == 'widget_money_value',
    );
    expect((money.arguments as Map)['data'], contains('12,000'));
  });

  test('Android 가 아니면 아무것도 하지 않는다', () async {
    WidgetService.debugSupportedOverride = false;
    await WidgetService.update();
    expect(calls, isEmpty);
  });
}

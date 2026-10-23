// 결제 알림 자동 기록 — 큐를 비워 지출로 적고, 같은 결제는 한 번만, 24시간 안의 취소는
// 자동으로 적은 행만 지운다. 인메모리 DB 와 가짜 리스너 통로로 돈다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/payments/data/payment_capture.dart';
import 'package:daily_app/features/payments/data/payment_gateway.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_payment_gateway.dart';

final _at = DateTime(2026, 10, 21, 12, 30);

Future<List<Map<String, Object?>>> _rows() async =>
    (await DatabaseHelper.database).query('expenses', orderBy: 'id');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakePaymentGateway gateway;
  late PaymentCapture capture;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'payment_capture_enabled': true});
    await DatabaseHelper.resetForTest();
    gateway = FakePaymentGateway();
    capture = PaymentCapture(gateway: gateway);
  });

  group('큐 비우기', () {
    test('켜져 있으면 결제를 출처 payment 지출로 적는다(가게·금액·분류·날짜)', () async {
      gateway.queue.add(paymentLine(4500, '카카오페이|결제 완료 · 스타벅스 역삼점', _at));
      final result = await capture.drain();

      expect(result.inserted.single.merchant, '스타벅스 역삼점');
      expect(result.months, {'2026-10'});
      final row = (await _rows()).single;
      expect(row['amount'], 4500);
      expect(row['merchant'], '스타벅스 역삼점');
      expect(row['category'], '카페');
      expect(row['date'], '2026-10-21');
      expect(row['source'], expenseSourcePayment);
    });

    test('가게로 적어 온 분류가 낱말 규칙보다 먼저다', () async {
      final repo = ExpensesRepository();
      for (var i = 0; i < 2; i++) {
        await repo.insertExpense(
          amount: 6000,
          category: '간식',
          merchant: '스타벅스',
          date: '2026-10-0${i + 1}',
        );
      }
      gateway.queue.add(paymentLine(4500, '스타벅스 역삼점 결제', _at));
      await capture.drain();
      expect((await _rows()).last['category'], '간식');
    });

    test('모르는 가게는 미분류(기타)로 적는다', () async {
      gateway.queue.add(paymentLine(9900, '이삭토스트 역삼점 결제', _at));
      await capture.drain();
      expect((await _rows()).single['category'], isNull);
    });

    test('같은 결제(금액·분·가게)는 한 번에 와도, 다시 와도 한 번만 적는다', () async {
      gateway.queue
        ..add(paymentLine(4500, '카카오페이|결제 완료 · 스타벅스', _at))
        ..add(
          paymentLine(
            4500,
            '스타벅스 결제했어요',
            _at.add(const Duration(seconds: 20)),
            pkg: 'viva.republica.toss',
          ),
        );
      await capture.drain();
      gateway.queue.add(paymentLine(4500, '카카오페이|결제 완료 · 스타벅스', _at));
      await capture.drain();
      expect(await _rows(), hasLength(1));

      // 몇 분 뒤 같은 가게·금액은 다른 결제다(커피 두 잔).
      gateway.queue.add(
        paymentLine(4500, '스타벅스 결제', _at.add(const Duration(minutes: 3))),
      );
      await capture.drain();
      expect(await _rows(), hasLength(2));
    });

    test('카드사 앱과 페이 앱이 가게를 달리 적어 알린 같은 결제는 한 번만 적는다', () async {
      gateway.queue
        ..add(
          paymentLine(
            6800,
            '[KB국민카드] 승인 스타벅스코리아',
            _at,
            pkg: 'com.kbcard.cxh.appcard',
          ),
        )
        ..add(
          paymentLine(
            6800,
            '스타벅스 역삼점 결제 완료',
            _at.add(const Duration(seconds: 50)),
            pkg: 'com.kakaopay.app',
          ),
        );
      await capture.drain();
      expect(await _rows(), hasLength(1));

      // 되돌린 결제도 다른 앱의 알림으로 다시 적지 않는다.
      final rows = await _rows();
      await capture.undo([
        CapturedExpense(
          id: rows.single['id'] as int,
          amount: 6800,
          merchant: rows.single['merchant'] as String?,
          category: rows.single['category'] as String?,
          date: rows.single['date'] as String,
        ),
      ]);
      gateway.queue.add(
        paymentLine(
          6800,
          '토스 결제 스타벅스',
          _at.add(const Duration(minutes: 1)),
          pkg: 'viva.republica.toss',
        ),
      );
      await capture.drain();
      expect(await _rows(), isEmpty);
    });

    test('다른 앱이라도 몇 분 떨어지거나 금액이 다르면 다른 결제다', () async {
      gateway.queue
        ..add(paymentLine(6800, '[신한카드] 승인 이디야', _at, pkg: 'com.shcard'))
        ..add(
          paymentLine(
            6800,
            '이디야 결제',
            _at.add(const Duration(minutes: 5)),
            pkg: 'com.kakaopay.app',
          ),
        )
        ..add(
          paymentLine(
            7200,
            '이디야 결제',
            _at.add(const Duration(seconds: 30)),
            pkg: 'com.kakaopay.app',
          ),
        );
      await capture.drain();
      expect(await _rows(), hasLength(3));
    });

    test('기록은 최근 300건만 남긴다', () async {
      SharedPreferences.setMockInitialValues({
        'payment_capture_enabled': true,
        'payment_capture_log': [
          for (var i = 0; i < PaymentCapture.maxLogEntries; i++)
            jsonEncode({'k': 'old$i', 't': 0}),
        ],
      });
      gateway.queue.add(paymentLine(4500, '스타벅스 결제', _at));
      await capture.drain();
      final log = (await SharedPreferences.getInstance()).getStringList(
        'payment_capture_log',
      )!;
      expect(log, hasLength(PaymentCapture.maxLogEntries));
      expect(jsonDecode(log.first)['k'], 'old1');
      expect(jsonDecode(log.last)['m'], '스타벅스');
    });

    test('겹친 비우기(시작·복귀)는 줄을 서서, 서로의 기록을 지우지 않는다', () async {
      // 비우기마다 다른 줄을 받는다 — 줄을 서지 않으면 둘 다 빈 기록을 읽고 나중에
      // 쓴 쪽이 먼저 쓴 열쇠를 덮는다.
      gateway.batches
        ..add([paymentLine(4500, '스타벅스 결제', _at)])
        ..add([
          paymentLine(5000, '메가커피 결제', _at.add(const Duration(minutes: 2))),
        ]);
      await Future.wait([
        capture.drain(),
        PaymentCapture(gateway: gateway).drain(),
      ]);

      final log = (await SharedPreferences.getInstance()).getStringList(
        'payment_capture_log',
      )!;
      expect([for (final s in log) jsonDecode(s)['m']], ['스타벅스', '메가커피']);
      expect(await _rows(), hasLength(2));
    });

    test('꺼져 있으면 쌓인 줄을 버리기만 하고 적지 않는다', () async {
      await capture.setEnabled(false);
      gateway.queue.add(paymentLine(4500, '스타벅스 결제', _at));
      final result = await capture.drain();
      expect(result.isEmpty, isTrue);
      expect(gateway.queue, isEmpty);
      expect(await _rows(), isEmpty);
    });

    test('끄는 순간 아직 옮기지 않은 큐도 버린다', () async {
      gateway.queue.add(paymentLine(4500, '스타벅스 결제', _at));
      await capture.setEnabled(false);
      expect(gateway.queue, isEmpty);
      expect(await capture.isEnabled(), isFalse);
    });

    test('지원하지 않는 플랫폼에서는 큐를 건드리지 않는다', () async {
      final ios = FakePaymentGateway(supported: false)
        ..queue.add(paymentLine(4500, '스타벅스 결제', _at));
      final result = await PaymentCapture(gateway: ios).drain();
      expect(result.isEmpty, isTrue);
      expect(ios.drains, 0);
    });

    test('되돌리면 행을 지우고, 같은 알림이 다시 와도 적지 않는다', () async {
      final line = paymentLine(4500, '스타벅스 결제', _at);
      gateway.queue.add(line);
      final result = await capture.drain();
      await capture.undo(result.inserted);
      expect(await _rows(), isEmpty);

      gateway.queue.add(line);
      await capture.drain();
      expect(await _rows(), isEmpty);
    });
  });

  group('취소 알림', () {
    Future<void> approve(DateTime at, {int amount = 12000}) async {
      gateway.queue.add(paymentLine(amount, '신한카드|승인 김밥천국', at));
      await capture.drain();
    }

    Future<PaymentCaptureResult> cancel(DateTime at, {int amount = 12000}) {
      gateway.queue.add(
        paymentLine(amount, '신한카드|승인취소 김밥천국', at, cancel: true),
      );
      return capture.drain();
    }

    test('24시간 안의 같은 금액 자동 기록을 지운다', () async {
      await approve(_at);
      final result = await cancel(_at.add(const Duration(minutes: 50)));
      expect(result.cancelled, 1);
      expect(result.months, {'2026-10'});
      expect(await _rows(), isEmpty);
    });

    test('같은 분에 온 취소도 중복으로 삼키지 않는다', () async {
      await approve(_at);
      await cancel(_at.add(const Duration(seconds: 30)));
      expect(await _rows(), isEmpty);
    });

    test('24시간이 지난 취소는 지우지 않는다', () async {
      await approve(_at);
      await cancel(_at.add(const Duration(hours: 25)));
      expect(await _rows(), hasLength(1));
    });

    test('손으로 적은 지출과 금액을 고친 자동 기록은 지우지 않는다', () async {
      final repo = ExpensesRepository();
      await repo.insertExpense(
        amount: 12000,
        merchant: '김밥천국',
        date: '2026-10-21',
      );
      await approve(_at.add(const Duration(minutes: 5)));
      final auto = (await _rows()).last['id'] as int;
      await repo.updateExpense(auto, amount: 13000);

      final result = await cancel(_at.add(const Duration(minutes: 30)));
      expect(result.cancelled, 0);
      expect(await _rows(), hasLength(2));
    });

    test('짝이 여럿이면 가게 이름이 같은 것을 지운다', () async {
      gateway.queue
        ..add(paymentLine(12000, '승인 김밥천국', _at))
        ..add(
          paymentLine(12000, '승인 맘스터치', _at.add(const Duration(minutes: 10))),
        );
      await capture.drain();
      await cancel(_at.add(const Duration(minutes: 20)));
      expect((await _rows()).single['merchant'], '맘스터치');
    });
  });

  group('백그라운드 작업', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
      NotificationService.debugReset();
      NotificationService.debugUsePlugin = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return call.method == 'initialize' ? true : null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      NotificationService.debugUsePlugin = false;
      NotificationService.debugReset();
    });

    test('적은 것이 있으면 요약 알림 한 건(누르면 가계부 탭), 바뀐 달을 남긴다', () async {
      gateway.queue
        ..add(paymentLine(4500, '스타벅스 결제', _at))
        ..add(
          paymentLine(12000, '김밥천국 승인', _at.add(const Duration(minutes: 40))),
        );
      await capture.runBackground();

      final shown = calls.singleWhere((c) => c.method == 'show');
      final args = shown.arguments as Map;
      expect(args['id'], PaymentCapture.notificationId);
      expect(args['body'], '자동으로 적은 지출 2건');
      expect(jsonDecode(args['payload'] as String), {'open_tab': 3});

      expect(await capture.takeBackgroundMonths(), {'2026-10'});
      expect(await capture.takeBackgroundMonths(), isEmpty);
    });

    test('적은 것이 없으면 알림을 띄우지 않는다', () async {
      await capture.runBackground();
      expect(calls.where((c) => c.method == 'show'), isEmpty);
    });
  });

  test('기기 기록 모두 지우기는 결제 기록과 큐를 지우고 스위치는 남긴다', () async {
    gateway.queue.add(paymentLine(4500, '스타벅스 결제', _at));
    await capture.drain();
    gateway.queue.add(paymentLine(5000, '메가커피 결제', _at));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('payment_capture_bg_months', ['2026-10']);

    await PaymentCapture.wipeRecords(prefs, gateway: gateway);
    expect(prefs.containsKey('payment_capture_log'), isFalse);
    expect(prefs.containsKey('payment_capture_bg_months'), isFalse);
    expect(gateway.queue, isEmpty);
    expect(prefs.getBool('payment_capture_enabled'), isTrue);
  });

  group('네이티브 통로(daily/payments)', () {
    const channel = MethodChannel('test/payments');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('payments'));

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    MethodChannelPaymentGateway gatewayOf({bool supported = true}) =>
        MethodChannelPaymentGateway(
          channel: channel,
          queueDirectory: () async => dir,
          supported: supported,
        );

    test('앱 화면이 있으면 채널로 큐를 비우고 허용 여부를 묻는다', () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return switch (call.method) {
          'drain' => ['a', 'b'],
          'isEnabled' => true,
          _ => null,
        };
      });
      final g = gatewayOf();
      expect(await g.drain(), ['a', 'b']);
      expect(await g.isListenerEnabled(), isTrue);
      await g.openSettings();
      expect(methods, ['drain', 'isEnabled', 'openSettings']);
    });

    test('채널이 없는 백그라운드 isolate 에서는 큐 파일을 직접 읽고 지운다', () async {
      File(
        '${dir.path}/${MethodChannelPaymentGateway.queueFileName}',
      ).writeAsStringSync('one\n\ntwo\n');
      final g = gatewayOf();
      expect(await g.drain(), ['one', 'two']);
      expect(dir.listSync(), isEmpty);
      expect(await g.drain(), isEmpty);
    });

    test('지원하지 않으면 채널을 부르지 않고, 실패는 꺼짐으로 본다', () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        throw PlatformException(code: 'boom');
      });
      expect(await gatewayOf(supported: false).drain(), isEmpty);
      expect(await gatewayOf(supported: false).isListenerEnabled(), isFalse);
      expect(methods, isEmpty);
      expect(await gatewayOf().isListenerEnabled(), isFalse);
    });
  });
}

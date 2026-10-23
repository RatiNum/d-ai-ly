// 결제 알림 리스너(Kotlin) ↔ Dart ↔ 처리방침 교차 검증.
//
// 이 저장소의 CI 컨테이너에서는 Android 를 빌드할 수 없다. 두 쪽이 큐 파일 이름·JSON 키·
// 스위치 키·채널 이름을 따로 들고 있어 한쪽만 바꾸면 빌드는 되고 기록만 조용히 끊기므로,
// 글자로 대조한다. 처리방침에 적은 숫자(60자·300건)도 코드와 같아야 한다.
import 'dart:io';

import 'package:daily_app/features/payments/data/payment_capture.dart';
import 'package:daily_app/features/payments/data/payment_gateway.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_payment_gateway.dart';

const _kotlinDir = 'android/app/src/main/kotlin/com/ratinum/daily_app';

String _read(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw StateError('$path 가 없습니다 (테스트는 app/ 에서 실행되어야 합니다)');
  }
  return file.readAsStringSync();
}

String get _listener => _read('$_kotlinDir/PaymentNotificationListener.kt');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('큐 파일 이름이 같다(백그라운드 isolate 는 Dart 가 같은 파일을 직접 비운다)', () {
    expect(
      _listener,
      contains('FILE_NAME = "${MethodChannelPaymentGateway.queueFileName}"'),
    );
  });

  test('리스너가 쓰는 JSON 키를 Dart 가 같은 이름으로 읽는다', () {
    final parser = _read('lib/features/payments/data/payment_parser.dart');
    for (final key in ['amount', 'text', 'pkg', 'postedAt', 'cancel']) {
      expect(_listener, contains('.put("$key"'), reason: key);
      expect(parser, contains("decoded['$key']"), reason: key);
    }
  });

  test('리스너가 보는 스위치는 설정의 그 스위치다(shared_preferences 의 flutter. 접두사)', () async {
    SharedPreferences.setMockInitialValues({});
    await PaymentCapture(gateway: FakePaymentGateway()).setEnabled(true);
    final keys = (await SharedPreferences.getInstance()).getKeys();
    expect(keys, ['payment_capture_enabled']);
    expect(_listener, contains('"FlutterSharedPreferences"'));
    expect(_listener, contains('"flutter.payment_capture_enabled"'));
  });

  test('채널 이름·메서드가 같고 MainActivity 가 채널을 등록한다', () {
    final gateway = _read('lib/features/payments/data/payment_gateway.dart');
    expect(gateway, contains("MethodChannel('daily/payments')"));
    expect(_listener, contains('"daily/payments"'));
    for (final method in ['isEnabled', 'openSettings', 'drain']) {
      expect(gateway, contains("'$method'"), reason: method);
      expect(_listener, contains('"$method" ->'), reason: method);
    }
    expect(
      _read('$_kotlinDir/MainActivity.kt'),
      contains('PaymentChannel.register(this, flutterEngine'),
    );
  });

  test('메신저 알림은 보낸 이가 카드사·은행·페이일 때만 본다(대화 속 금액을 적지 않게)', () {
    expect(_listener, contains('"com.kakao.talk"'));
    expect(
      _listener,
      contains('pkg in messengers && !issuerWords.containsMatchIn(title)'),
    );
  });

  test('매니페스트의 리스너는 시스템만 붙을 수 있고, 이름 문자열이 있다', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    final service = RegExp(
      r'<service[^>]*\.PaymentNotificationListener[\s\S]*?</service>',
    ).firstMatch(manifest)?.group(0);
    expect(service, isNotNull);
    expect(
      service,
      contains(
        'android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"',
      ),
    );
    expect(
      service,
      contains('android.service.notification.NotificationListenerService'),
    );
    expect(
      _read('android/app/src/main/res/values/payment_strings.xml'),
      contains('name="payment_listener_label"'),
    );
  });

  test('처리방침의 숫자가 코드와 같다(조각 길이·최근 결제 기록 수)', () {
    final limit = RegExp(r'TEXT_LIMIT = (\d+)').firstMatch(_listener)?.group(1);
    expect(limit, isNotNull);
    final policy = _read('assets/privacy_ko.md').replaceAll('\n', ' ');
    expect(policy, contains('$limit자로 줄인 조각'));
    expect(policy, contains('최근 ${PaymentCapture.maxLogEntries}건'));
    expect(policy, contains('알림 글은 가계부에 저장하지 않습니다'));
    expect(policy, contains('알림 글과 가게 이름은 서버로 보내지 않습니다'));
    expect(policy, contains('결제 알림 자동 기록은 설정에서 끌 수 있습니다'));
  });
}

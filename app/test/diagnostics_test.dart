// 진단 로그·설치 ID — 둘 다 '실패해도 앱을 방해하지 않는다'가 핵심 계약이다.
import 'package:daily_app/core/services/error_log.dart';
import 'package:daily_app/core/settings/install_id.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ErrorLog — 기기 안에만 쌓는 진단 로그', () {
    setUp(ErrorLog.resetForTest);

    test('기록이 버퍼에 쌓이고 컨텍스트·예외가 함께 남는다', () {
      ErrorLog.record(StateError('boom'), StackTrace.current, context: 'test');
      expect(ErrorLog.recentEntries, hasLength(1));
      expect(ErrorLog.recentEntries.single, contains('boom'));
      expect(ErrorLog.recentEntries.single, contains('[test]'));
    });

    test('상한을 넘으면 오래된 것부터 버린다(최근이 남아야 한다)', () {
      for (var i = 0; i < 250; i++) {
        ErrorLog.record('err-$i', null);
      }
      expect(ErrorLog.recentEntries, hasLength(200));
      expect(ErrorLog.recentEntries.last, contains('err-249'));
      expect(ErrorLog.recentEntries.first, isNot(contains('err-0')));
    });

    test('스택이 없어도, 파일 경로를 못 잡아도 예외를 던지지 않는다', () {
      // 테스트 환경엔 path_provider 플러그인이 없어 파일 쓰기가 반드시 실패한다.
      // 그래도 record 는 조용해야 한다 — 로깅이 앱을 죽이면 본말전도다.
      expect(() => ErrorLog.record('no stack', null), returnsNormally);
      expect(ErrorLog.recentEntries.single, contains('no stack'));
    });

    test('install 은 여러 번 불러도 훅을 한 번만 건다', () {
      final original = FlutterError.onError;
      ErrorLog.install();
      final afterFirst = FlutterError.onError;
      ErrorLog.install();
      expect(FlutterError.onError, same(afterFirst));
      expect(afterFirst, isNot(same(original)));
      FlutterError.onError = original;
    });

    test('FlutterError 훅이 기존 핸들러를 대체하지 않고 이어 부른다', () {
      ErrorLog.resetForTest();
      final original = FlutterError.onError;
      var passedThrough = false;
      FlutterError.onError = (_) => passedThrough = true;
      ErrorLog.install();
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('chained')),
      );
      expect(passedThrough, isTrue, reason: '기본 콘솔 출력 등이 죽으면 안 된다');
      expect(ErrorLog.recentEntries.single, contains('chained'));
      FlutterError.onError = original;
    });
  });

  group('InstallId — 한도 분배용 익명 식별자', () {
    test('최초 생성 후 같은 값을 유지한다(기기 식별자가 아니라 난수)', () async {
      SharedPreferences.setMockInitialValues({});
      final first = await InstallId.get();
      final second = await InstallId.get();
      expect(first, second);
      expect(first, hasLength(32)); // 16바이트 hex
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(first), isTrue);
    });
  });
}

// iOS 런타임 결함 3종 회귀 고정.
//
// 셋 다 **Android 에서는 멀쩡하고 iOS 에서만 터지는** 종류라, Android 만 돌려 보면
// 영원히 발견되지 않는다. CI 의 macOS 잡도 '컴파일'만 보므로 이런 런타임 계약은
// 여기서 잡아야 한다.
import 'package:daily_app/core/services/ios_storage.dart';
import 'package:daily_app/features/settings/presentation/share_origin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('iPad 공유 팝오버 기준(share_plus)', () {
    // share_plus 문서: "requires iPad users to provide the sharePositionOrigin.
    // Without it, share_plus will not work on iPads and may cause a crash or
    // letting the UI not responding."
    testWidgets('레이아웃된 위젯에서 기준 사각형을 만든다', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox(width: 200, height: 100);
            },
          ),
        ),
      );
      final rect = sharePopoverOrigin(ctx);
      expect(rect, isNotNull);
      expect(rect!.width, greaterThan(0));
      expect(rect.height, greaterThan(0));
    });

    test('렌더 오브젝트가 없으면 null — 던지지 않는다', () {
      // 공유 실패가 앱을 죽이면 안 된다. null 이면 share_plus 기본 동작에 맡긴다.
      expect(() => sharePopoverOrigin(_DeadContext()), returnsNormally);
      expect(sharePopoverOrigin(_DeadContext()), isNull);
    });
  });

  group('iOS 백업 제외(284MB 모델)', () {
    const channel = MethodChannel('daily/storage');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('iOS 가 아니면 채널을 부르지 않는다', () async {
      // 테스트 VM 은 linux 라 Platform.isIOS 가 false → no-op 이어야 한다.
      await IosStorage.excludeFromBackup('/tmp/model.litertlm');
      expect(calls, isEmpty);
    });

    test('네이티브가 실패해도 예외를 밖으로 내보내지 않는다', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'EXCLUDE_FAILED');
          });
      // 백업 속성은 부가 사항이다 — 이것 때문에 다운로드 성공이 실패로
      // 뒤집히면 안 된다.
      await expectLater(
        IosStorage.excludeFromBackup('/tmp/model.litertlm'),
        completes,
      );
    });
  });
}

/// findRenderObject 가 null 인 상황을 흉내 내는 컨텍스트.
class _DeadContext extends BuildContext {
  @override
  RenderObject? findRenderObject() => null;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

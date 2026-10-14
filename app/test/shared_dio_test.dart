// 백엔드 호출은 Dio 하나(연결 풀 하나)를 함께 쓴다 — 입력창 포커스의 /health 프리웜이
// 데운 연결(TLS 포함)을 곧이은 /parse 가 그대로 쓰게.
import 'dart:typed_data';

import 'package:daily_app/core/constants/api_constants.dart';
import 'package:daily_app/core/network/dio_factory.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/prewarm_service.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 나간 요청의 경로만 적고 빈 JSON 으로 답한다.
class _Recorder implements HttpClientAdapter {
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('프리웜 /health 와 /parse 가 같은 Dio 로 나간다', () async {
    SharedPreferences.setMockInitialValues({});
    final original = sharedDio.httpClientAdapter;
    final recorder = _Recorder();
    sharedDio.httpClientAdapter = recorder;
    addTearDown(() => sharedDio.httpClientAdapter = original);

    PrewarmService.ping();
    await ApiService().parse(text: '점심 12000원');
    await pumpEventQueue();

    expect(recorder.paths, containsAll(['/health', ApiConstants.parse]));
  });

  test('쉬는 연결을 Dio 기본(3초)보다 오래 남긴다 — 문장을 치는 사이 닫히지 않게', () {
    final adapter = sharedDio.httpClientAdapter as IOHttpClientAdapter;
    final client = adapter.createHttpClient!();
    addTearDown(client.close);
    expect(client.idleTimeout, idleConnectionTimeout);
    expect(
      idleConnectionTimeout,
      greaterThanOrEqualTo(const Duration(seconds: 15)),
    );
  });
}

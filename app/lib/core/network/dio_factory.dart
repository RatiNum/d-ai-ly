import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../constants/api_constants.dart';
import '../constants/usertest_flag.dart';
import '../services/auth_service.dart';
import '../settings/install_id.dart';
import 'http_adapter_io.dart'
    if (dart.library.js_interop) 'http_adapter_web.dart';

/// 앱 전체가 함께 쓰는 Dio 하나 — 연결 풀(TLS 포함)을 서비스끼리 나눈다.
///
/// 입력창 포커스의 /health 프리웜이 데운 연결을 곧이은 /parse 가 그대로 쓴다. 예전에는
/// 서비스마다 Dio(= HttpClient)를 따로 만들어 프리웜이 /parse 의 연결을 데우지 못했다.
/// 서비스별 시간 제한은 BaseOptions 를 바꾸지 말고 요청의 Options 로 준다
/// (ApiService.parseTimeout).
final Dio sharedDio = _buildDio();

/// 쉬는 연결을 남겨 두는 시간. Dio 기본(3초)이면 문장을 치는 사이 프리웜 연결이 닫혔다.
const Duration idleConnectionTimeout = Duration(seconds: 30);

/// 공통 Dio 구성. ApiConstants.apiKey 가 있으면 x-api-key 헤더를 붙인다.
///
/// 여기에 더해 요청마다 **설치별 익명 ID**(x-install-id)를 실어 보낸다 — 서버가 분당
/// 한도를 설치 단위로 나눌 수 있게 하기 위함이다(공유 API 키 한 개로 한도를 세면 한
/// 사용자가 전체 한도를 소진한다). 상세·한계는 [InstallId] 와 backend/core/rate_limit.py.
Dio _buildDio() {
  final headers = <String, dynamic>{};
  if (ApiConstants.apiKey != null) {
    headers['x-api-key'] = ApiConstants.apiKey;
  }
  // 웹 사용자 테스트 빌드는 키 대신 공개 표시를 보낸다(usertest_flag.dart).
  if (kUserTestBuild) headers['x-client'] = userTestClientHeader;
  final dio = Dio(
    BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: headers,
    ),
  );
  dio.httpClientAdapter = createHttpAdapter(idleConnectionTimeout);
  // 인터셉터에서 붙인다 — 최초 1회는 SharedPreferences 를 읽어야 해서 동기 생성자
  // 안에서는 만들 수 없다. 어느 쪽이든 실패해도 요청은 그대로 진행한다:
  //   install-id 없음 → 한도 기준이 키/IP 로 내려갈 뿐
  //   ID 토큰 없음   → 익명(설치 단위)으로 동작할 뿐 — 로그인은 선택이다.
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        try {
          options.headers['x-install-id'] = await InstallId.get();
        } catch (e) {
          debugPrint('install id 생략: $e');
        }
        try {
          final token = await AuthService.instance.idToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
        } catch (e) {
          debugPrint('auth 토큰 생략(익명 진행): $e');
        }
        handler.next(options);
      },
    ),
  );
  return dio;
}

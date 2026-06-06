import 'package:dio/dio.dart';

import '../constants/api_constants.dart';

/// 공통 Dio 인스턴스. ApiConstants.apiKey 가 있으면 x-api-key 헤더를 붙인다.
Dio buildDio() {
  final headers = <String, dynamic>{};
  if (ApiConstants.apiKey != null) {
    headers['x-api-key'] = ApiConstants.apiKey;
  }
  return Dio(
    BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: headers,
    ),
  );
}

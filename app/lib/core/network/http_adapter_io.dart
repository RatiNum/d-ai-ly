import 'dart:io' show HttpClient;

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// 모바일·데스크톱 — 쉬는 연결을 [idle] 동안 남겨 프리웜이 데운 연결을 /parse 가 쓴다.
HttpClientAdapter createHttpAdapter(Duration idle) =>
    IOHttpClientAdapter(createHttpClient: () => HttpClient()..idleTimeout = idle);

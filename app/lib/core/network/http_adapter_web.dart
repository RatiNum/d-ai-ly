import 'package:dio/browser.dart';
import 'package:dio/dio.dart';

/// 웹(사용자 테스트 빌드) — 브라우저의 fetch/XHR 로 보낸다. 연결 유지는 브라우저가 맡는다.
HttpClientAdapter createHttpAdapter(Duration idle) => BrowserHttpClientAdapter();

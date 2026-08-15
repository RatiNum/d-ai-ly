import 'dart:async' show runZonedGuarded, unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app.dart';
import 'core/licenses.dart';
import 'core/services/background_worker.dart';
import 'core/services/error_log.dart';
import 'core/services/function_gemma_llm.dart';
import 'core/services/push_service.dart';
import 'core/services/widget_service.dart';

void main() {
  // 프레임워크가 잡는 오류와 못 잡는 비동기 오류를 같은 로컬 로그로 모은다.
  // 외부 리포터를 붙이지 않는 대신(개인 데이터 로컬 전용 원칙), 릴리스에서 무슨 일이
  // 났는지 볼 수단은 있어야 한다 — 설정 > 진단 로그.
  ErrorLog.install();
  runZonedGuarded(_bootstrap, (error, stack) {
    ErrorLog.record(error, stack, context: 'zone');
  });
}

void _bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  // 번들 자산(Pretendard 폰트·Gemma 파생 모델) 고지를 라이선스 화면에 등록.
  registerAppLicenses();
  // 온디바이스 LLM(.litertlm) 엔진 등록. runApp 전에 await 하면 플랫폼 채널
  // 준비 전이라 멈출 수 있어 Future 를 서비스에 주입하고 사용 시점에 기다린다.
  FunctionGemmaLlm.gemmaReady = FlutterGemma.initialize(
    inferenceEngines: const [LiteRtLmEngine()],
  );
  // 데스크톱(Windows/Linux/macOS)에서는 sqflite FFI 로 SQLite 를 사용한다.
  // (모바일은 기본 sqflite 플러그인 사용 — 이 분기를 타지 않음.)
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  // 매일 넛지 점검 백그라운드 작업 등록(미지원 플랫폼은 내부에서 무시).
  registerDailyNudgeWorker();
  // FCM 토큰 등록·포그라운드 수신(비차단 — 실패해도 앱 동작 무관).
  unawaited(PushService.init());
  // 홈스크린 위젯을 앱 시작 시 1회 최신화(Android 외 플랫폼은 내부에서 무시).
  unawaited(WidgetService.update());
  // 온디바이스 LLM 스모크/도전 세트 평가(FG_SMOKE·FG_EVAL define 시에만 동작).
  unawaited(FunctionGemmaLlm.maybeRunSmokeTest());
  unawaited(FunctionGemmaLlm.maybeRunChallengeEval());
  runApp(const ProviderScope(child: DailyApp()));
}

import 'dart:async' show runZonedGuarded, unawaited;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app.dart';
import 'app_restart.dart';
import 'core/database/web_database_stub.dart'
    if (dart.library.js_interop) 'core/database/web_database.dart';
import 'core/licenses.dart';
import 'core/platform/platform_caps.dart';
import 'core/services/background_worker.dart';
import 'core/services/error_log.dart';
import 'core/services/function_gemma_llm.dart';
import 'core/services/push_service.dart';
import 'core/services/widget_service.dart';
import 'core/settings/app_prefs.dart';
import 'providers/settings_provider.dart';
import 'shared/widgets/build_failure.dart';

void main() {
  // 프레임워크가 잡는 오류와 못 잡는 비동기 오류를 같은 로컬 로그로 모은다.
  // 외부 리포터를 붙이지 않는 대신(개인 데이터 로컬 전용 원칙), 릴리스에서 무슨 일이
  // 났는지 볼 수단은 있어야 한다 — 설정 > 진단 로그.
  ErrorLog.install();
  // 릴리스의 기본 오류 위젯은 10만 px 회색 상자라, 긴 목록의 한 줄만 실패해도 회색 벽이
  // 생긴다(11-27 '설정에서 회색 화면에 갇힌다' 제보 대응) — 그 줄은 접고, 화면 전체면
  // 안내와 '뒤로'를 둔다.
  if (!kDebugMode) ErrorWidget.builder = buildFailureWidget;
  runZonedGuarded(_bootstrap, (error, stack) {
    ErrorLog.record(error, stack, context: 'zone');
  });
}

Future<void> _bootstrap() async {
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
  if (PlatformCaps.ffiSqlite) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  // 웹(사용자 테스트 빌드)은 브라우저 안 SQLite(wasm)를 쓴다. 다른 플랫폼에서는 빈 함수.
  if (PlatformCaps.isWeb) useWebDatabase();
  // 매일 넛지 점검 백그라운드 작업 등록(미지원 플랫폼은 내부에서 무시).
  registerDailyNudgeWorker();
  // FCM 토큰 등록·포그라운드 수신(비차단 — 실패해도 앱 동작 무관).
  unawaited(PushService.init());
  // 홈스크린 위젯을 앱 시작 시 1회 최신화(Android 외 플랫폼은 내부에서 무시).
  unawaited(WidgetService.update());
  // 온디바이스 LLM 스모크/도전 세트 평가(FG_SMOKE·FG_EVAL define 시에만 동작).
  unawaited(FunctionGemmaLlm.maybeRunSmokeTest());
  unawaited(FunctionGemmaLlm.maybeRunChallengeEval());
  // 저장된 밝기·테마 색으로 첫 프레임부터 그린다(기본값으로 그렸다가 넘어가는 깜빡임 방지).
  // 인스턴스는 메모리에 값을 들고 있어, 다시 만들기(AppRestart)로 생긴 새 스코프는 그때의
  // 저장값을 읽는다.
  final prefs = await SharedPreferences.getInstance();
  runApp(
    AppRestart(
      child: ProviderScope(
        overrides: [
          initialThemeChoiceProvider.overrideWith(
            (ref) => themeChoiceFromName(AppPrefs.themeChoiceOf(prefs)),
          ),
          initialPaletteProvider.overrideWith(
            (ref) => paletteFromName(AppPrefs.themePaletteOf(prefs)),
          ),
        ],
        child: const DailyApp(),
      ),
    ),
  );
}

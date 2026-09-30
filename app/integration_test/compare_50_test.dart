// 타 앱 비교 50문장 — D-AI-LY 온라인·오프라인 열을 기기에서 자동으로 돈다.
//
// 앱을 띄우지 않고 앱과 같은 코드 경로를 지난다:
//   온라인  = ApiService.parse → harmonizeBackendCalls (입력 제출 컨트롤러와 동일)
//   오프라인 = FunctionGemmaLlm.parse → 비면 RuleBasedOfflineLlm (오프라인 체인과 동일)
// 결과는 JSON 으로 써서 finetune/compare_score.py 가 채점한다.
//
// 실행(맥, 모델 설치 상태, 로컬 백엔드 또는 Railway). 맥 앱은 샌드박스라 저장소
// 경로와 /tmp 를 읽고 쓸 수 없으므로 문장 파일과 결과 파일은 앱 컨테이너의 tmp 에 둔다:
//   C=~/Library/Containers/com.ratinum.daily/Data/tmp
//   cp docs/experiments/compare_50.json $C/
//   cd app && flutter test integration_test/compare_50_test.dart -d macos \
//     --dart-define=API_BASE=http://127.0.0.1:8000 \
//     --dart-define=COMPARE_CASES=$C/compare_50.json \
//     --dart-define=COMPARE_OUT=$C/compare_daily.json \
//     --dart-define=COMPARE_MODES=online,offline
//   cp $C/compare_daily.json /tmp/ && \
//     python3 ../finetune/compare_score.py /tmp/compare_daily.json --md
//
// 오프라인 열은 Wi-Fi 를 끌 필요가 없다 — 온디바이스 체인을 직접 부른다(강등 판정이
// 아니라 체인 자체의 정확도를 재는 것이므로).
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:dio/dio.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _casesPath = String.fromEnvironment('COMPARE_CASES');
const _outPath = String.fromEnvironment(
  'COMPARE_OUT',
  defaultValue: '/tmp/compare_daily.json',
);
const _modes = String.fromEnvironment(
  'COMPARE_MODES',
  defaultValue: 'online,offline',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test(
    'compare_50 — D-AI-LY 온라인·오프라인 결과를 JSON 으로 남긴다',
    () async {
      expect(
        _casesPath,
        isNotEmpty,
        reason: '--dart-define=COMPARE_CASES=<compare_50.json 절대 경로> 가 필요하다',
      );
      final cases =
          (jsonDecode(File(_casesPath).readAsStringSync())['cases'] as List)
              .cast<Map<String, dynamic>>();
      final modes = _modes.split(',').map((m) => m.trim()).toSet();
      final results = <Map<String, dynamic>>[];

      if (modes.contains('online')) {
        final api = ApiService();
        for (final c in cases) {
          final text = c['text'] as String;
          final sw = Stopwatch()..start();
          final rec = <String, dynamic>{
            'id': c['id'],
            'mode': 'online',
            'calls': [],
            'q': false,
            'route': 'backend',
            'ms': null,
            'error': null,
          };
          try {
            final r = await api.parse(
              text: text,
              contextTab: 'home',
              mode: 'coach',
            );
            rec['ms'] = sw.elapsedMilliseconds;
            if (r['success'] != true) {
              rec['error'] = r['error_code'] ?? 'rejected';
            } else {
              final funcs = ((r['functions_called'] as List?) ?? const [])
                  .map((f) => Map<String, dynamic>.from(f as Map))
                  .toList();
              rec['q'] = r['needs_clarification'] == true;
              rec['message'] = r['message'];
              rec['calls'] = harmonizeBackendCalls(funcs, text);
            }
          } on DioException catch (e) {
            rec['ms'] = sw.elapsedMilliseconds;
            rec['error'] = 'dio ${e.response?.statusCode ?? e.type.name}';
          }
          results.add(rec);
          // ignore: avoid_print
          print(
            'online ${c['id']} ${rec['ms']}ms ${rec['error'] ?? (rec['calls'] as List).map((x) => x['name']).toList()}',
          );
        }
      }

      if (modes.contains('offline')) {
        FunctionGemmaLlm.gemmaReady ??= FlutterGemma.initialize(
          inferenceEngines: const [LiteRtLmEngine()],
        );
        final model = FunctionGemmaLlm.instance;
        const rules = RuleBasedOfflineLlm();
        final available = await model.isAvailable();
        // ignore: avoid_print
        print('offline model available: $available');
        for (final c in cases) {
          if (c['online_only'] == true) continue;
          final text = c['text'] as String;
          final sw = Stopwatch()..start();
          final rec = <String, dynamic>{
            'id': c['id'],
            'mode': 'offline',
            'calls': [],
            'q': false,
            'route': 'none',
            'ms': null,
            'error': null,
          };
          try {
            var calls = await model.parse(text, basicOnly: true);
            var route = 'model';
            if (calls.isEmpty) {
              calls = await rules.parse(text, basicOnly: true);
              route = calls.isEmpty ? 'none' : 'rules';
            }
            rec['ms'] = sw.elapsedMilliseconds;
            rec['calls'] = calls;
            rec['route'] = route;
          } catch (e) {
            rec['ms'] = sw.elapsedMilliseconds;
            rec['error'] = e.runtimeType.toString();
          }
          results.add(rec);
          // ignore: avoid_print
          print(
            'offline ${c['id']} ${rec['ms']}ms ${rec['route']} ${(rec['calls'] as List).map((x) => x['name']).toList()}',
          );
        }
      }

      final out = {
        'today': todayYmd(),
        'modes': modes.toList(),
        'results': results,
      };
      File(
        _outPath,
      ).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
      // ignore: avoid_print
      print('wrote $_outPath (${results.length} results)');
      expect(results, isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 30)),
  );
}

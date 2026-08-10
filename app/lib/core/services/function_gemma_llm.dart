import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:path_provider/path_provider.dart';

import 'korean_datetime.dart';
import 'on_device_llm.dart';

/// FunctionGemma 270M(LiteRT-LM, q8 ~289MB) 온디바이스 구현 — BASIC 4함수.
///
/// 모델 파일이 앱 지원 디렉터리(`models/functiongemma.litertlm`)에 있을 때만
/// 활성화되고, 없거나 초기화에 실패하면 빈 결과를 돌려 규칙 파서 폴백을 탄다.
/// 엔진 등록은 main.dart 의 `FlutterGemma.initialize(inferenceEngines:)` 에서.
class FunctionGemmaLlm implements OnDeviceLlm {
  FunctionGemmaLlm._();

  static final FunctionGemmaLlm instance = FunctionGemmaLlm._();

  static const _fileName = 'functiongemma.litertlm';

  InferenceModel? _model;
  bool _initFailed = false;

  /// BASIC 4함수 도구 정의 — backend/functions.py 와 동일 스키마(영문 요약).
  /// eKV 1024 컨텍스트 제약으로 설명은 최소화한다.
  static final List<Tool> _tools = [
    const Tool(
      name: 'add_calendar',
      description: 'Add a calendar event on a specific date.',
      parameters: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'description': 'Event title.'},
          'date': {'type': 'string', 'description': 'Date YYYY-MM-DD.'},
          'time': {'type': 'string', 'description': 'Time HH:MM 24h.'},
          'alarm_yn': {
            'type': 'integer',
            'description': '1 to set alarm, else 0.',
          },
        },
        'required': ['title', 'date'],
      },
    ),
    const Tool(
      name: 'set_alarm',
      description: 'Set a (repeating) alarm at a time of day.',
      parameters: {
        'type': 'object',
        'properties': {
          'label': {'type': 'string', 'description': 'Alarm label.'},
          'time': {'type': 'string', 'description': 'Time HH:MM 24h.'},
          'repeat': {
            'type': 'string',
            'description': 'daily, weekdays, weekly...',
          },
        },
        'required': ['label', 'time'],
      },
    ),
    const Tool(
      name: 'add_expense',
      description: 'Record a spending/expense.',
      parameters: {
        'type': 'object',
        'properties': {
          'amount': {
            'type': 'number',
            'description': 'Amount in KRW, digits only.',
          },
          'category': {
            'type': 'string',
            'description': 'e.g. food, transport.',
          },
          'merchant': {'type': 'string', 'description': 'Store name.'},
          'date': {
            'type': 'string',
            'description': 'Date YYYY-MM-DD if mentioned.',
          },
        },
        'required': ['amount'],
      },
    ),
    const Tool(
      name: 'add_income',
      description: 'Record an income.',
      parameters: {
        'type': 'object',
        'properties': {
          'amount': {
            'type': 'number',
            'description': 'Amount in KRW, digits only.',
          },
          'category': {
            'type': 'string',
            'description': 'e.g. salary, allowance.',
          },
          'is_recurring': {
            'type': 'integer',
            'description': '1 if monthly recurring.',
          },
        },
        'required': ['amount'],
      },
    ),
  ];

  static const Set<String> _allowed = {
    'add_calendar',
    'set_alarm',
    'add_expense',
    'add_income',
  };

  Future<String> modelPath() async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/models/$_fileName';
  }

  /// 모델 파일 존재 여부(= 온디바이스 경로 사용 가능 여부).
  Future<bool> isAvailable() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return File(await modelPath()).exists();
    } catch (_) {
      return false;
    }
  }

  Future<InferenceModel?> _ensureModel() async {
    if (_model != null) return _model;
    if (_initFailed) return null;
    try {
      final path = await modelPath();
      if (!await File(path).exists()) return null;
      debugPrint('FunctionGemma: loading $path');
      await FlutterGemma.installModel(
        modelType: ModelType.functionGemma,
        fileType: ModelFileType.litertlm,
      ).fromFile(path).install();
      _model = await FlutterGemma.getActiveModel(maxTokens: 1024);
      debugPrint('FunctionGemma: model ready');
      return _model;
    } catch (e) {
      debugPrint('FunctionGemma init failed: $e');
      _initFailed = true;
      return null;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return const [];
    final model = await _ensureModel();
    if (model == null) return const [];
    try {
      final chat = await model.createChat(
        tools: _tools,
        modelType: ModelType.functionGemma,
        supportsFunctionCalls: true, // 기본 false — 미지정 시 tools 무시됨
        temperature: 0.1,
        topK: 1,
      );
      // 상대 날짜('내일' 등) 환산을 돕기 위해 오늘 날짜를 함께 전달.
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await chat.addQuery(
        Message.text(text: 'Today is $today. $text', isUser: true),
      );
      final calls = <Map<String, dynamic>>[];
      // 에뮬레이터 ARM 변환 실행은 매우 느릴 수 있어 타임아웃을 넉넉히 둔다.
      final stream = chat.generateChatResponseAsync().timeout(
        const Duration(seconds: 180),
        onTimeout: (sink) => sink.close(),
      );
      await for (final r in stream) {
        if (r is FunctionCallResponse) {
          calls.add({
            'name': r.name,
            'arguments': Map<String, dynamic>.from(r.args),
          });
        } else if (r is ParallelFunctionCallResponse) {
          for (final c in r.calls) {
            calls.add({
              'name': c.name,
              'arguments': Map<String, dynamic>.from(c.args),
            });
          }
        }
      }
      // 파인튜닝 데모 함수 등 정의 밖 호출은 걸러내고, 날짜·시각은 코드로 보정.
      return calls
          .where((c) => _allowed.contains(c['name']))
          .map(
            (c) => _fixDateTime(
              c['name'] as String,
              c['arguments'] as Map<String, dynamic>,
              text,
            ),
          )
          .toList();
    } catch (e) {
      debugPrint('FunctionGemma parse failed: $e');
      return const [];
    }
  }

  /// 날짜 산술은 270M 이 월말/연말 롤오버에서 틀리므로 결정적 코드로 덮어쓴다.
  /// 텍스트에 날짜 표현이 없으면: 지출은 date 제거(앱이 오늘 처리),
  /// 일정은 모델 값 유지(best effort).
  Map<String, dynamic> _fixDateTime(
    String name,
    Map<String, dynamic> args,
    String text,
  ) {
    if (name == 'add_calendar' || name == 'add_expense') {
      final d = extractKoreanDate(text);
      if (d != null) {
        args['date'] = d;
      } else if (name == 'add_expense') {
        args.remove('date'); // 환각 방지 — 언급 없으면 오늘로
      }
    }
    if (name == 'add_calendar' || name == 'set_alarm') {
      final tm = extractKoreanTime(text);
      if (tm != null) args['time'] = tm;
    }
    return {'name': name, 'arguments': args};
  }
}

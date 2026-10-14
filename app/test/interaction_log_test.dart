// 상호작용 로그 + 메타데이터 추출 파이프라인.
//
// 이 데이터는 프리미엄 기능(회고·패턴 분석·변화 추적)의 재료이고 스키마는 나중에
// 소급 적용이 어렵다. 그래서 지금 고정해야 하는 것은 '값이 맞는가'보다
//   ① 추출이 실패해도 **원문은 남는가**
//   ② 기록이 실패해도 **사용자 작업은 영향을 안 받는가**
// 두 가지다 — 둘 중 하나라도 어긋나면 나중에 복구할 방법이 없다.
import 'dart:convert';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/backup/backup_service.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/insights/data/meta_extraction_pipeline.dart';
import 'package:daily_app/features/settings/data/device_data_wiper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 매번 실패하는 추출기 — 원문 보존을 확인하기 위한 것.
class _AlwaysFails implements MetaExtractor {
  @override
  String get name => 'always-fails';

  @override
  Future<InteractionMeta?> extract(Map<String, Object?> interaction) async {
    throw StateError('추출 실패');
  }
}

/// null 을 돌려주는 추출기(= 이번엔 못 뽑았다).
class _ReturnsNull implements MetaExtractor {
  @override
  String get name => 'returns-null';

  @override
  Future<InteractionMeta?> extract(Map<String, Object?> _) async => null;
}

/// 특정 문장에서만 던지고 나머지는 규칙 추출기에 위임한다.
class _FailsOn implements MetaExtractor {
  const _FailsOn(this.text);
  final String text;

  @override
  String get name => 'fails-on';

  @override
  Future<InteractionMeta?> extract(Map<String, Object?> interaction) {
    if (interaction['input_text'] == text) throw StateError('추출 실패');
    return const RuleBasedMetaExtractor().extract(interaction);
  }
}

/// 기기 밖 파일은 건드리지 않는 백업 서비스.
class _NoBackups extends BackupService {
  @override
  Future<int> deleteLocalBackups() async => 0;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late InteractionRepository repo;

  setUp(() async {
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.resetForTest();
    repo = InteractionRepository();
  });

  group('원문 적재', () {
    test('입력과 함수 호출이 그대로 남는다', () async {
      final id = await repo.logInteraction(
        inputText: '스타벅스에서 4500원 썼어',
        functions: [
          {
            'name': 'add_expense',
            'arguments': {'amount': 4500},
          }
        ],
        contextTab: 'expenses',
      );
      expect(id, isNotNull);

      final rows = await repo.recent();
      expect(rows, hasLength(1));
      expect(rows.first['input_text'], '스타벅스에서 4500원 썼어');
      expect(rows.first['context_tab'], 'expenses');
      final funcs = jsonDecode(rows.first['functions_json'] as String) as List;
      expect(funcs.single['name'], 'add_expense');
    });

    test('기본 sync_state 는 local_only — 동의 없이 서버로 나가지 않는다', () async {
      await repo.logInteraction(inputText: '테스트', functions: const []);
      final rows = await repo.recent();
      expect(rows.first['sync_state'], 'local_only');
    });

    test('온디바이스 강등 경로를 구분해 남긴다', () async {
      await repo.logInteraction(
        inputText: '테스트',
        functions: const [],
        source: 'on_device',
      );
      expect((await repo.recent()).first['source'], 'on_device');
    });

    test('가까운 시각의 입력은 같은 세션으로 묶인다', () async {
      final base = DateTime.utc(2026, 8, 15, 10);
      await repo.logInteraction(inputText: 'a', functions: const [], at: base);
      await repo.logInteraction(
          inputText: 'b',
          functions: const [],
          at: base.add(const Duration(minutes: 5)));
      // 간격을 넘기면 새 세션.
      await repo.logInteraction(
          inputText: 'c',
          functions: const [],
          at: base.add(const Duration(hours: 2)));

      final sessions =
          (await repo.recent()).map((r) => r['session_id']).toSet();
      expect(sessions, hasLength(2));
    });
  });

  group('추출 실패 격리 — 여기가 이 설계의 핵심', () {
    test('추출기가 던져도 원문은 그대로 남는다', () async {
      await repo.logInteraction(inputText: '오늘 힘들었어', functions: const []);

      final result = await MetaExtractionPipeline(
        extractor: _AlwaysFails(),
        repository: repo,
      ).runOnce();

      expect(result.attempted, 1);
      expect(result.succeeded, 0);
      final rows = await repo.recent();
      expect(rows, hasLength(1), reason: '원문이 사라지면 복구할 방법이 없다');
      expect(rows.first['input_text'], '오늘 힘들었어');
      expect(rows.first['emotion'], isNull, reason: '메타데이터만 비어 있어야 한다');
    });

    test('실패한 건은 다음 회차에 다시 시도된다', () async {
      await repo.logInteraction(inputText: '오늘 힘들었어', functions: const []);
      await MetaExtractionPipeline(extractor: _AlwaysFails(), repository: repo)
          .runOnce();

      // 여전히 미추출 목록에 남아 있어야 한다.
      expect(await repo.pendingExtraction(), hasLength(1));

      final second = await MetaExtractionPipeline(
        extractor: const RuleBasedMetaExtractor(),
        repository: repo,
      ).runOnce();
      expect(second.succeeded, 1);
      expect(await repo.pendingExtraction(), isEmpty);
    });

    test('null 을 돌려준 건도 소진되지 않는다', () async {
      await repo.logInteraction(inputText: 'x', functions: const []);
      await MetaExtractionPipeline(extractor: _ReturnsNull(), repository: repo)
          .runOnce();
      expect(await repo.pendingExtraction(), hasLength(1));
    });

    test('한 건이 실패해도 나머지는 처리된다', () async {
      for (final t in ['좋았어', '애매해', '힘들었어']) {
        await repo.logInteraction(inputText: t, functions: const []);
      }
      final result = await MetaExtractionPipeline(
        extractor: const _FailsOn('애매해'),
        repository: repo,
      ).runOnce();
      expect(result.attempted, 3);
      expect(result.succeeded, 2);
    });

    test('빈 원문이 배치 앞자리를 영구 점거하지 않는다 (poison-pill)', () async {
      // 빈 원문은 어떤 추출기도 null 을 돌려줘 메타가 생기지 않는다. 그런 행이
      // LIMIT 개 쌓이면 오래된 순 정렬에서 영원히 앞을 막아 새 행이 추출되지 않는다.
      for (var i = 0; i < 60; i++) {
        await repo.logInteraction(
          inputText: '',
          functions: const [],
          at: DateTime(2026, 1, 1, 0, i),
        );
      }
      await repo.logInteraction(
        inputText: '오늘 정말 좋았어',
        functions: const [],
        at: DateTime(2026, 2, 1),
      );
      final pending = await repo.pendingExtraction();
      expect(pending.map((r) => r['input_text']), ['오늘 정말 좋았어'],
          reason: '빈 원문 60건이 앞을 막아 실제 입력이 배치에 못 들어갔다');
    });
  });

  group('메타데이터 저장', () {
    test('배열은 JSON 으로 왕복한다', () async {
      final id = await repo.logInteraction(
          inputText: 'x', functions: const []);
      await repo.saveMeta(
        interactionId: id!,
        emotion: 'positive',
        sentimentScore: 0.5,
        topics: const ['지출', '목표'],
        goalsMentioned: const ['토익'],
        extractor: 'test',
      );
      final row = (await repo.recent()).first;
      expect(row['emotion'], 'positive');
      expect(row['sentiment_score'], 0.5);
      expect(jsonDecode(row['topics_json'] as String), ['지출', '목표']);
      expect(jsonDecode(row['goals_json'] as String), ['토익']);
    });

    test('재추출은 덮어쓴다(모델 교체 후 갱신)', () async {
      final id =
          await repo.logInteraction(inputText: 'x', functions: const []);
      await repo.saveMeta(interactionId: id!, emotion: 'neutral');
      await repo.saveMeta(interactionId: id, emotion: 'positive');
      final rows = await repo.recent();
      expect(rows, hasLength(1), reason: '중복 행이 생기면 집계가 어긋난다');
      expect(rows.first['emotion'], 'positive');
    });
  });

  group('규칙 기반 초안 추출기', () {
    test('근거가 없으면 점수를 지어내지 않는다', () async {
      // '중립 0점'으로 적으면 실제로는 판단 불가인 것이 데이터에 섞인다.
      final meta = await const RuleBasedMetaExtractor()
          .extract({'input_text': '내일 3시 회의', 'functions_json': '[]'});
      expect(meta!.sentimentScore, isNull);
      expect(meta.emotion, isNull);
    });

    test('함수 호출에서 주제를 뽑는다', () async {
      final meta = await const RuleBasedMetaExtractor().extract({
        'input_text': '점심 만원 썼어',
        'functions_json': '[{"name":"add_expense"}]',
      });
      expect(meta!.topics, contains('지출'));
    });
  });

  test('기기 기록 지우기는 원문과 메타데이터를 함께 지운다', () async {
    SharedPreferences.setMockInitialValues({});
    final id = await repo.logInteraction(inputText: 'x', functions: const []);
    await repo.saveMeta(interactionId: id!, emotion: 'positive');
    await DeviceDataWiper(backups: _NoBackups()).wipeAll();
    expect(await repo.recent(), isEmpty);
    final db = await DatabaseHelper.database;
    expect(
      (await db.query('interaction_meta')).length,
      0,
      reason: '메타데이터만 남으면 고아 행이 된다',
    );
  });
}

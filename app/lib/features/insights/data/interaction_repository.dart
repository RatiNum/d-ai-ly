import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../../../core/database/database_helper.dart';

/// 상호작용 원문 + 메타데이터 접근 계층.
///
/// 프리미엄 기능(회고·패턴 분석·변화 추적)의 재료를 쌓는다. 스키마는 나중에 소급
/// 적용이 어려우므로 지금부터 남긴다 — 원문만 쌓으면 만들 수 있는 기능의 폭이 좁다.
///
/// **저장 위치는 기기 로컬이 기본이다.** 서버 동기화는 사용자가 명시적으로 동의한
/// 경우에만 일어나고, 그 상태는 `sync_state` 가 들고 있다.
class InteractionRepository {
  /// 하나의 '세션'으로 묶는 간격. 이보다 오래 쉬면 새 세션으로 본다.
  ///
  /// 30분은 웹 분석의 관례를 따른 값이고 근거 있는 실측치가 아니다 — 실사용
  /// 데이터가 쌓이면 재검토할 것.
  static const sessionGap = Duration(minutes: 30);

  /// 원문 1건 적재. 실패해도 **예외를 던지지 않는다**.
  ///
  /// 이 기록은 사용자가 요청한 일(일정 등록·지출 기록)의 부산물이다. 로그를
  /// 남기지 못했다고 해서 사용자가 방금 한 작업이 실패로 보이면 안 된다.
  /// 반환값은 새 행의 id — 메타데이터 추출이 이 값을 참조한다(실패 시 null).
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    try {
      final db = await DatabaseHelper.database;
      final now = (at ?? DateTime.now()).toUtc();
      return await db.insert('interaction_log', {
        'session_id': await _sessionIdFor(now),
        'occurred_at': now.toIso8601String(),
        'input_text': inputText,
        'context_tab': contextTab,
        'source': source,
        'functions_json': jsonEncode(functions),
        'sync_state': 'local_only',
      });
    } catch (e) {
      debugPrint('interaction 기록 실패(무시): $e');
      return null;
    }
  }

  /// 직전 상호작용과의 간격으로 세션을 가른다.
  ///
  /// 세션 ID 를 따로 관리하지 않고 매번 계산하는 이유: 앱이 죽었다 살아나도
  /// 같은 규칙으로 이어지고, 상태를 들고 다니지 않아 틀어질 여지가 없다.
  Future<String> _sessionIdFor(DateTime now) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'interaction_log',
      columns: ['session_id', 'occurred_at'],
      orderBy: 'occurred_at DESC',
      limit: 1,
    );
    if (rows.isNotEmpty) {
      final last = DateTime.tryParse(rows.first['occurred_at'] as String? ?? '');
      if (last != null && now.difference(last) < sessionGap) {
        return rows.first['session_id'] as String;
      }
    }
    return 's-${now.toIso8601String()}';
  }

  /// 메타데이터가 아직 없는 원문 — 배치 추출 대상.
  Future<List<Map<String, Object?>>> pendingExtraction({int limit = 50}) async {
    final db = await DatabaseHelper.database;
    return db.rawQuery(
      'SELECT l.* FROM interaction_log l '
      'LEFT JOIN interaction_meta m ON m.interaction_id = l.id '
      // 빈 원문은 추출기가 항상 null 을 돌려줘 메타가 생기지 않는다 — 제외하지
      // 않으면 그런 행 LIMIT 개가 영원히 앞자리를 점거해 새 행이 추출되지 않는다.
      "WHERE m.interaction_id IS NULL AND l.input_text != '' "
      'ORDER BY l.occurred_at ASC LIMIT ?',
      [limit],
    );
  }

  /// 추출 결과 저장. 같은 행을 다시 추출하면 덮어쓴다(모델 교체 후 재추출).
  Future<void> saveMeta({
    required int interactionId,
    String? emotion,
    double? sentimentScore,
    List<String>? topics,
    List<String>? goalsMentioned,
    String? sessionSummary,
    String? extractor,
  }) async {
    final db = await DatabaseHelper.database;
    await db.insert(
      'interaction_meta',
      {
        'interaction_id': interactionId,
        'emotion': emotion,
        'sentiment_score': sentimentScore,
        'topics_json': topics == null ? null : jsonEncode(topics),
        'goals_json': goalsMentioned == null ? null : jsonEncode(goalsMentioned),
        'session_summary': sessionSummary,
        'extracted_at': DateTime.now().toUtc().toIso8601String(),
        'extractor': extractor,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 원문 + 메타데이터 조인. 메타데이터가 없으면 그 필드만 null 이다
  /// (추출 실패가 원문을 가리지 않는다).
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async {
    final db = await DatabaseHelper.database;
    return db.rawQuery(
      'SELECT l.*, m.emotion, m.sentiment_score, m.topics_json, m.goals_json, '
      '       m.session_summary, m.extractor '
      'FROM interaction_log l '
      'LEFT JOIN interaction_meta m ON m.interaction_id = l.id '
      'ORDER BY l.occurred_at DESC LIMIT ?',
      [limit],
    );
  }

  /// 특정 출처의 기록만(예: 'ampm_correction' — 오전/오후 원탭 정정 이력).
  Future<List<Map<String, Object?>>> bySource(String source, {int limit = 200}) async {
    final db = await DatabaseHelper.database;
    return db.query(
      'interaction_log',
      where: 'source = ?',
      whereArgs: [source],
      orderBy: 'occurred_at DESC',
      limit: limit,
    );
  }

  /// 사용자가 기록을 지우는 경로 — 로컬 전용 원칙에서 삭제는 반드시 있어야 한다.
  Future<void> deleteAll() async {
    final db = await DatabaseHelper.database;
    await db.delete('interaction_meta');
    await db.delete('interaction_log');
  }
}

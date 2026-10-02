import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite/sqflite.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/network/dio_factory.dart';
import '../../../core/settings/app_prefs.dart';

/// 동의 기반 인사이트 업로더(FR-17).
///
/// 보내는 것: 동의한 시각 이후 기록의 **추출 메타데이터**(감정·점수·주제·실행된
/// 함수 이름·탭·시 단위 시각). 보내지 않는 것: 입력 원문, 함수 인자(금액·제목·날짜).
/// 동의를 끄면 [withdraw] 가 서버 사본 삭제를 요청한다.
class InsightsUploader {
  InsightsUploader({
    Dio? dio,
    AppPrefs? prefs,
    Future<Database> Function()? database,
  }) : _dio = dio ?? buildDio(),
       _prefs = prefs ?? AppPrefs(),
       _database = database ?? (() => DatabaseHelper.database);

  final Dio _dio;
  final AppPrefs _prefs;
  final Future<Database> Function() _database;

  static const batchSize = 200;

  /// 기록 1건 → 서버 행. 원문·인자를 버리는 곳이 여기 한 곳이다.
  static Map<String, dynamic> toEvent(Map<String, Object?> row) {
    final occurred = DateTime.parse(row['occurred_at'] as String).toUtc();
    final functions = <String>[];
    try {
      for (final f
          in jsonDecode((row['functions_json'] as String?) ?? '[]') as List) {
        final name = (f as Map)['name'];
        if (name is String) functions.add(name);
      }
    } catch (_) {}
    List<String> topics = const [];
    try {
      topics = [
        for (final t
            in jsonDecode((row['topics_json'] as String?) ?? '[]') as List)
          t as String,
      ];
    } catch (_) {}
    String two(int v) => v.toString().padLeft(2, '0');
    return {
      'client_id': row['id'],
      'occurred_hour':
          '${occurred.year}-${two(occurred.month)}-${two(occurred.day)}T${two(occurred.hour)}',
      'context_tab': row['context_tab'],
      'source': row['source'],
      'functions': functions.take(12).toList(),
      'emotion': row['emotion'],
      'sentiment': (row['sentiment_score'] as num?)?.toDouble(),
      'topics': topics,
      'extractor': row['extractor'],
    };
  }

  /// 한 번 올린다. 올린 건수(동의 안 했거나 보낼 것이 없으면 0).
  Future<int> runOnce() async {
    if (!await _prefs.insightsServerSync()) return 0;
    final since = await _prefs.insightsSyncSince();
    if (since == null) return 0;
    try {
      final db = await _database();
      // 메타데이터 추출이 끝난 기록만 — 추출 전 기록은 다음 회차에.
      final rows = await db.rawQuery(
        '''
        SELECT l.id, l.occurred_at, l.context_tab, l.source, l.functions_json,
               m.emotion, m.sentiment_score, m.topics_json, m.extractor
          FROM interaction_log l
          JOIN interaction_meta m ON m.interaction_id = l.id
         WHERE l.occurred_at >= ? AND l.sync_state != 'synced'
         ORDER BY l.id
         LIMIT ?
        ''',
        [since, batchSize],
      );
      if (rows.isEmpty) return 0;
      final res = await _dio.post(
        ApiConstants.insightsSync,
        data: {
          'events': [for (final r in rows) toEvent(r)],
        },
      );
      if ((res.data as Map)['success'] != true) return 0;
      final ids = [for (final r in rows) r['id'] as int];
      await db.update(
        'interaction_log',
        {'sync_state': 'synced'},
        where: 'id IN (${List.filled(ids.length, '?').join(',')})',
        whereArgs: ids,
      );
      return ids.length;
    } catch (e) {
      debugPrint('insights upload skipped: $e');
      return 0;
    }
  }

  /// 동의 철회 — 서버 사본 삭제를 요청하고, 기기 표시는 다시 '기기 전용'으로.
  Future<bool> withdraw() async {
    try {
      final db = await _database();
      await db.update('interaction_log', {
        'sync_state': 'local_only',
      }, where: "sync_state = 'synced'");
      final res = await _dio.delete(ApiConstants.insightsSync);
      return (res.data as Map)['success'] == true;
    } catch (e) {
      debugPrint('insights withdraw failed: $e');
      return false;
    }
  }
}

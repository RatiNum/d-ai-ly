// 동의 기반 인사이트 업로더 — 동의 전 기록·원문·인자는 나가지 않는다.
import 'dart:convert';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/settings/app_prefs.dart';
import 'package:daily_app/features/insights/data/insights_uploader.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Capture extends Interceptor {
  final requests = <RequestOptions>[];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    requests.add(options);
    handler.resolve(
      Response(
        requestOptions: options,
        statusCode: 200,
        data: {'success': true, 'stored': 1, 'deleted': 1},
      ),
    );
  }
}

Future<int> _log(String at, String text) async {
  final db = await DatabaseHelper.database;
  final id = await db.insert('interaction_log', {
    'session_id': 's',
    'occurred_at': at,
    'input_text': text,
    'context_tab': 'home',
    'source': 'backend',
    'functions_json': jsonEncode([
      {
        'name': 'add_expense',
        'arguments': {'amount': 4500, 'merchant': '스타벅스'},
      },
    ]),
  });
  await db.insert('interaction_meta', {
    'interaction_id': id,
    'emotion': 'negative',
    'sentiment_score': -1.0,
    'topics_json': jsonEncode(['지출']),
    'extracted_at': at,
    'extractor': 'rules-v1',
  });
  return id;
}

void main() {
  late Dio dio;
  late _Capture cap;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    cap = _Capture();
    dio = Dio()..interceptors.add(cap);
  });

  test('동의 안 했으면 아무것도 보내지 않는다', () async {
    await _log('2026-10-02T12:00:00.000Z', '커피 4500원 힘들다');
    expect(await InsightsUploader(dio: dio).runOnce(), 0);
    expect(cap.requests, isEmpty);
  });

  test('동의 이후 기록만, 원문·인자 없이, 한 번만 보낸다', () async {
    await _log('2020-01-01T00:00:00.000Z', '동의 전 기록');
    await AppPrefs().setInsightsServerSync(true);
    final after = DateTime.now().toUtc().add(const Duration(seconds: 1));
    final id = await _log(after.toIso8601String(), '커피 4500원 힘들다');

    final up = InsightsUploader(dio: dio);
    expect(await up.runOnce(), 1);
    final body = jsonEncode(cap.requests.single.data);
    expect(body, isNot(contains('4500')));
    expect(body, isNot(contains('스타벅스')));
    expect(body, isNot(contains('힘들다')));
    final event = (cap.requests.single.data as Map)['events'][0] as Map;
    expect(event['client_id'], id);
    expect(event['functions'], ['add_expense']);
    expect(event['topics'], ['지출']);
    expect(
      event['occurred_hour'],
      matches(RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}$')),
    );

    expect(await up.runOnce(), 0, reason: '이미 올린 기록');
  });

  test('철회하면 서버 삭제 요청, 기기 표시는 기기 전용으로', () async {
    await AppPrefs().setInsightsServerSync(true);
    await _log(
      DateTime.now().toUtc().add(const Duration(seconds: 1)).toIso8601String(),
      'x',
    );
    final up = InsightsUploader(dio: dio);
    await up.runOnce();
    await AppPrefs().setInsightsServerSync(false);
    expect(await up.withdraw(), isTrue);
    expect(cap.requests.last.method, 'DELETE');
    final db = await DatabaseHelper.database;
    final rows = await db.query('interaction_log', columns: ['sync_state']);
    expect(rows.every((r) => r['sync_state'] == 'local_only'), isTrue);
    expect(await AppPrefs().insightsSyncSince(), isNull);
  });
}

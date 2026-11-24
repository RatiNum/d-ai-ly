import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 사용자 테스트 기록을 서버로 보낸다 — 보내기 전까지는 이 브라우저에 쌓아 둔다.
///
/// 한 건마다 순번(seq)을 붙여 서버가 같은 건을 두 번 받아도 한 번만 남긴다. 네트워크가
/// 끊겼거나 창을 새로 고쳐도 보내지 못한 것은 다음에 이어서 보낸다.
class UtUploader {
  UtUploader({
    required this.session,
    required Dio dio,
    this.path = '/usertest/events',
    DateTime Function()? clock,
  }) : _dio = dio,
       _clock = clock ?? DateTime.now;

  final String session;
  final String path;
  final Dio _dio;
  final DateTime Function() _clock;

  static const _outboxKey = 'usertest_outbox';
  static const _seqKey = 'usertest_seq';
  static const _batch = 40;

  final List<Map<String, Object?>> _outbox = [];
  int _seq = 0;
  bool _loaded = false;
  bool _sending = false;
  Timer? _retry;
  Duration _backoff = const Duration(seconds: 3);

  /// 보내지 못한 건수(화면에 '저장 중' 표시용).
  final ValueNotifier<int> pending = ValueNotifier(0);

  Future<void> load() async {
    if (_loaded) return;
    final p = await SharedPreferences.getInstance();
    _seq = p.getInt(_seqKey) ?? 0;
    final raw = p.getString(_outboxKey);
    if (raw != null) {
      try {
        for (final e in jsonDecode(raw) as List) {
          if (e is Map) _outbox.add(e.cast<String, Object?>());
        }
      } catch (_) {
        // 깨진 값은 버린다(보낸 것까지 다시 보내는 것보다 낫다).
      }
    }
    _loaded = true;
    pending.value = _outbox.length;
    if (_outbox.isNotEmpty) unawaited(flush());
  }

  /// 한 건을 쌓고 곧바로 보내기를 시도한다.
  Future<void> add(String type, Map<String, Object?> data) async {
    await load();
    _outbox.add({
      'seq': _seq++,
      't': _clock().toIso8601String(),
      'type': type,
      'data': data,
    });
    pending.value = _outbox.length;
    await _persist();
    unawaited(flush());
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_seqKey, _seq);
    await p.setString(_outboxKey, jsonEncode(_outbox));
  }

  /// 쌓인 것을 묶어서 보낸다. 실패하면 점점 늦게 다시 시도한다.
  Future<void> flush() async {
    if (_sending || _outbox.isEmpty) return;
    _sending = true;
    try {
      while (_outbox.isNotEmpty) {
        final chunk = _outbox.take(_batch).toList();
        await _dio.post<Object?>(
          path,
          data: {'session': session, 'events': chunk},
          options: Options(receiveTimeout: const Duration(seconds: 15)),
        );
        final sent = chunk.map((e) => e['seq']).toSet();
        _outbox.removeWhere((e) => sent.contains(e['seq']));
        pending.value = _outbox.length;
        await _persist();
      }
      _backoff = const Duration(seconds: 3);
    } catch (e) {
      debugPrint('usertest upload later: $e');
      _retry?.cancel();
      _retry = Timer(_backoff, () => unawaited(flush()));
      final next = _backoff * 2;
      _backoff = next > const Duration(minutes: 1)
          ? const Duration(minutes: 1)
          : next;
    } finally {
      _sending = false;
    }
  }

  void dispose() {
    _retry?.cancel();
    pending.dispose();
  }

  /// 테스트용 — 쌓인 것을 본다.
  @visibleForTesting
  List<Map<String, Object?>> get outbox => List.unmodifiable(_outbox);
}

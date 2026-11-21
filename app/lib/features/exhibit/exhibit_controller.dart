import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/exhibit_log_store.dart';
import 'data/exhibit_probe.dart';
import 'data/exhibit_training.dart';

@immutable
class ExhibitLogState {
  const ExhibitLogState({
    this.loaded = false,
    this.enabled = false,
    this.inputs = 0,
    this.fixes = 0,
  });

  final bool loaded;
  final bool enabled;

  /// 남은 입력 기록 수와 정정 기록 수(설정 줄에 보여 준다).
  final int inputs;
  final int fixes;

  ExhibitLogState copyWith({bool? enabled, int? inputs, int? fixes}) =>
      ExhibitLogState(
        loaded: true,
        enabled: enabled ?? this.enabled,
        inputs: inputs ?? this.inputs,
        fixes: fixes ?? this.fixes,
      );
}

final exhibitLogStoreProvider = Provider<ExhibitLogStore>(
  (ref) => ExhibitLogStore(),
);

/// 내보낸 파일의 시각 — 테스트에서 고정한다.
final exhibitClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 전시 기록 — 켜져 있는 동안 [ExhibitProbe] 의 이벤트를 파일에 붙인다.
class ExhibitLogController extends Notifier<ExhibitLogState> {
  StreamSubscription<Map<String, Object?>>? _sub;

  ExhibitLogStore get _store => ref.read(exhibitLogStoreProvider);

  @override
  ExhibitLogState build() {
    ref.onDispose(() => _sub?.cancel());
    unawaited(_load());
    return const ExhibitLogState();
  }

  Future<void> _load() async {
    final on = await _store.enabled();
    // 앱 시작 때 도는 일이라 파일을 못 읽어도(플러그인 없는 환경 등) 앱을 막지 않는다.
    var events = const <Map<String, Object?>>[];
    try {
      events = await _store.readAll();
    } catch (e) {
      debugPrint('exhibit log load failed(무시): $e');
    }
    state = state.copyWith(
      enabled: on,
      inputs: events.where((e) => e['type'] == 'input').length,
      fixes: events.where((e) => e['type'] == 'fix').length,
    );
    _listen(on);
  }

  void _listen(bool on) {
    unawaited(_sub?.cancel());
    _sub = null;
    if (!on) return;
    _sub = ExhibitProbe.events.listen((e) {
      unawaited(_store.append(e));
      state = e['type'] == 'input'
          ? state.copyWith(inputs: state.inputs + 1)
          : state.copyWith(fixes: state.fixes + 1);
    });
  }

  Future<void> setEnabled(bool value) async {
    await _store.setEnabled(value);
    state = state.copyWith(enabled: value);
    _listen(value);
  }

  Future<void> clear() async {
    await _store.clear();
    state = state.copyWith(inputs: 0, fixes: 0);
  }

  /// 내보낼 두 파일을 만든다 — 학습·평가 후보(가린 문장)와 이벤트 원본.
  ///
  /// 원본에도 문장이 들어 있어 친 문장·해석한 문장은 가린다(호출 인자는 후보 파일과 같이).
  Future<List<File>> writeExport({Directory? into}) async {
    final events = await _store.readAll();
    final dir = into ?? await getTemporaryDirectory();
    final now = ref.read(exhibitClockProvider)();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
    final rows = exhibitTrainingRows(events);
    final candidates = File(
      p.join(dir.path, 'exhibit_candidates_$stamp.jsonl'),
    );
    await candidates.writeAsString(
      rows.map(jsonEncode).map((l) => '$l\n').join(),
    );
    final raw = File(p.join(dir.path, 'exhibit_events_$stamp.jsonl'));
    await raw.writeAsString(
      events
          .map(
            (e) => {
              ...e,
              if (e['typed'] is String) 'typed': maskPersonal('${e['typed']}'),
              if (e['text'] is String) 'text': maskPersonal('${e['text']}'),
            },
          )
          .map(jsonEncode)
          .map((l) => '$l\n')
          .join(),
    );
    return [candidates, raw];
  }
}

final exhibitLogControllerProvider =
    NotifierProvider<ExhibitLogController, ExhibitLogState>(
      ExhibitLogController.new,
    );

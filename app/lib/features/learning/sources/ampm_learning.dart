import 'package:flutter/material.dart' show Icons;

import '../../../core/learning/learning_source.dart';
import '../../../l10n/app_localizations.dart';
import '../../input/data/ampm_correction.dart';
import '../../insights/data/interaction_repository.dart';

/// 오전·오후 고친 것 — 결과 알림의 '오전으로/오후로'를 누른 기록으로 시(1~12)마다
/// 이 사용자의 오전·오후를 배운다. 배운 쪽은 문장이 오전·오후를 말하지 않았을 때만 쓴다.
///
/// 끄면 제출할 때 배운 선호를 넘기지 않는다(규칙 기본값 그대로). 고친 기록은 계속
/// 남아 다시 켜면 돌아온다. 초기화하면 그 시각 전에 고친 것은 세지 않는다.
class AmpmLearning extends LearningSource {
  const AmpmLearning(this._interactions);

  static const sourceId = 'ampm_preference';

  final InteractionRepository _interactions;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.learnAmpmTitle;

  @override
  String description(AppLocalizations l) => l.learnAmpmDesc;

  /// 초기화 뒤에 고친 기록에서 센 시별 선호(켜짐과 상관없이).
  Future<Map<int, String>> learned() async {
    final since = await LearningPrefs.since(id);
    final rows = await _interactions.bySource(ampmCorrectionSource);
    return AmpmCorrectionService.preferenceFrom([
      for (final r in rows)
        if (_after(r['occurred_at'], since))
          r['functions_json'] as String? ?? '[]',
    ]);
  }

  /// 제출에 쓸 선호 — 꺼져 있으면 빈 값.
  Future<Map<int, String>> preference() async {
    if (!await isEnabled()) return const {};
    return learned();
  }

  /// '8시는 저녁으로 봐요' — 시 순서대로.
  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final pref = await learned();
    final hours = pref.keys.toList()..sort();
    return [
      for (final h in hours)
        LearnedFact(
          l.learnAmpmFact(h, ampmWhenLabel(l, h, pm: pref[h] == 'pm')),
          icon: Icons.schedule_rounded,
        ),
    ];
  }

  static bool _after(Object? occurredAt, DateTime? since) {
    if (since == null) return true;
    final at = DateTime.tryParse(occurredAt as String? ?? '');
    return at != null && !at.isBefore(since);
  }
}

/// 12시간제 [hour12] 를 오전([pm] false)·오후로 본 때 — '아침으로', '저녁으로'.
String ampmWhenLabel(AppLocalizations l, int hour12, {required bool pm}) {
  if (pm) {
    if (hour12 == 12) return l.learnAmpmNoon;
    if (hour12 <= 5) return l.learnAmpmAfternoon;
    if (hour12 <= 8) return l.learnAmpmEvening;
    return l.learnAmpmNight;
  }
  if (hour12 == 12) return l.learnAmpmNight;
  if (hour12 <= 5) return l.learnAmpmDawn;
  if (hour12 <= 9) return l.learnAmpmMorning;
  return l.learnAmpmForenoon;
}

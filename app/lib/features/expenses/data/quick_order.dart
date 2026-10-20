import 'package:flutter/material.dart';

import '../../../core/learning/learning_source.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import 'expenses_repository.dart';
import 'quick_learning.dart';
import 'quick_money_catalog.dart';

/// 첫 줄 칸 수 — 간편 입력 격자(휴대폰 폭 4칸)의 첫 줄.
const quickFirstRow = 4;

/// 분류 순서를 배우는 기간 — 최근 8주.
const quickOrderWeeks = 8;

/// '지금 시간쯤'의 폭 — 지금 시각 앞뒤 2시간(분).
const quickOrderWindowMinutes = 120;

/// 지금 시간쯤 기록이 이만큼은 있어야 앞으로 옮긴다(한 번 쓴 것으로는 옮기지 않는다).
const quickOrderMinNear = 2;

/// 전체 빈도의 무게 — 지금 시간쯤 기록 1건이 최근 8주 전체 기록 10건과 같다.
const quickOrderOverallWeight = 0.1;

bool _isWeekend(DateTime d) =>
    d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;

/// 하루 안 두 시각(0시부터 분)의 거리 — 자정을 넘어 잰다(23:30 과 0:30 은 60분).
int _minutesApart(int a, int b) {
  final d = (a - b).abs();
  return d > 720 ? 1440 - d : d;
}

/// 첫 줄 정렬 점수(분류 id → 점수) — 지금 이 시각에 시트를 열었을 때.
///
/// 점수 = 최근 [quickOrderWeeks]주 동안 지금과 같은 종류의 날(평일·주말)에 지금 시각
/// 앞뒤 [quickOrderWindowMinutes]분 안에 기록한 횟수 + 그 기간에 쓴 전체 횟수 ×
/// [quickOrderOverallWeight]. 지금 시간쯤 기록이 [quickOrderMinNear]번 미만인 분류는
/// 넣지 않는다(손으로 둔 자리를 지킨다). 시각은 쓴 날에 바로 적은 기록만 센다 —
/// 지난 날을 몰아 적은 기록(데모 데이터 포함)은 기록 시각에 뜻이 없다.
Map<String, double> quickOrderScores(
  Iterable<QuickRecord> records,
  DateTime now,
) => _scoresAt(
  records,
  now: now,
  weekend: _isWeekend(now),
  minute: now.hour * 60 + now.minute,
);

Map<String, double> _scoresAt(
  Iterable<QuickRecord> records, {
  required DateTime now,
  required bool weekend,
  required int minute,
}) {
  final from = now.subtract(const Duration(days: quickOrderWeeks * 7));
  final fromDay = ymd(from);
  final near = <String, int>{};
  final total = <String, int>{};
  for (final r in records) {
    if (r.date.compareTo(fromDay) >= 0) {
      total[r.categoryId] = (total[r.categoryId] ?? 0) + 1;
    }
    final at = r.createdAt;
    if (at == null || at.isBefore(from) || ymd(at) != r.date) continue;
    if (_isWeekend(at) != weekend) continue;
    if (_minutesApart(at.hour * 60 + at.minute, minute) >
        quickOrderWindowMinutes) {
      continue;
    }
    near[r.categoryId] = (near[r.categoryId] ?? 0) + 1;
  }
  return {
    for (final e in near.entries)
      if (e.value >= quickOrderMinNear)
        e.key: e.value + quickOrderOverallWeight * (total[e.key] ?? 0),
  };
}

/// 보이는 분류에 첫 줄 정렬을 적용한다 — 첫 [quickFirstRow]칸 안에서만 점수 높은 분류를
/// 앞에 두고(점수가 같거나 없으면 손으로 둔 순서), 둘째 줄부터는 그대로 둔다. 첫 줄 밖의
/// 분류를 끌어올리지 않는다.
List<QuickCategory> orderFirstRow(
  List<QuickCategory> visible,
  Map<String, double> scores,
) {
  if (scores.isEmpty || visible.length < 2) return visible;
  final n = visible.length < quickFirstRow ? visible.length : quickFirstRow;
  final head = [for (var i = 0; i < n; i++) (i, visible[i])];
  head.sort((a, b) {
    final d = (scores[b.$2.id] ?? 0).compareTo(scores[a.$2.id] ?? 0);
    return d != 0 ? d : a.$1.compareTo(b.$1);
  });
  return [for (final (_, c) in head) c, ...visible.skip(n)];
}

/// '배운 것'에 보여 줄 시간대 — 그 시각에 시트를 열었다고 보고 첫 줄 맨 앞을 센다.
enum _Slot {
  morning(8 * 60),
  lunch(12 * 60 + 30),
  afternoon(15 * 60 + 30),
  evening(19 * 60),
  night(22 * 60 + 30);

  const _Slot(this.minute);
  final int minute;

  String label(AppLocalizations l) => switch (this) {
    _Slot.morning => l.quickOrderSlotMorning,
    _Slot.lunch => l.quickOrderSlotLunch,
    _Slot.afternoon => l.quickOrderSlotAfternoon,
    _Slot.evening => l.quickOrderSlotEvening,
    _Slot.night => l.quickOrderSlotNight,
  };
}

/// 간편 입력 분류 자동 정렬(`quick_order`) — 시트를 여는 시각에 자주 쓰는 분류를 첫 줄
/// 앞에 둔다. 분류 편집의 '쓰는 시간에 맞춰 첫 줄 자동 정렬' 스위치가 이 켜짐 값이다.
class QuickOrderLearning extends LearningSource {
  QuickOrderLearning(
    this._repo,
    this._prefs, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  final ExpensesRepository _repo;
  final AppPrefs _prefs;
  final DateTime Function() _clock;

  @override
  String get id => 'quick_order';

  @override
  String title(AppLocalizations l) => l.quickOrderLearnTitle;

  @override
  String description(AppLocalizations l) => l.quickOrderLearnDesc;

  /// 시트를 [now] 에 열 때의 첫 줄 점수. 꺼져 있으면 빈 값(손으로 둔 순서 그대로).
  Future<Map<String, double>> scores(
    List<QuickRecord> records,
    DateTime now,
  ) async {
    if (!await isEnabled()) return const {};
    return quickOrderScores(
      quickRecordsSince(records, await LearningPrefs.since(id)),
      now,
    );
  }

  /// '평일 아침에는 카페, 점심·오후에는 식비를 첫 줄 앞에 둬요' — 종류(지출·수입)와
  /// 평일·주말마다 한 줄. 시간대마다 지금 첫 줄에서 맨 앞에 오는 분류를 보여 준다.
  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final now = _clock();
    final since = await LearningPrefs.since(id);
    final korean = l.localeName.startsWith('ko');
    final out = <LearnedFact>[];
    for (final kind in QuickMoneyKind.values) {
      final records = quickRecordsSince(
        await loadQuickRecords(
          _repo,
          kind,
          now: now,
          days: quickOrderWeeks * 7,
        ),
        since,
      );
      if (records.isEmpty) continue;
      final head = resolveVisible(
        kind,
        await _prefs.quickCategories(kind.name),
      ).take(quickFirstRow).toList();
      for (final weekend in const [false, true]) {
        // (시간대 이름들, 맨 앞 분류) — 이웃한 시간대가 같은 분류면 묶는다.
        final groups = <(List<String>, QuickCategory)>[];
        _Slot? prev;
        for (final slot in _Slot.values) {
          final s = _scoresAt(
            records,
            now: now,
            weekend: weekend,
            minute: slot.minute,
          );
          final top = orderFirstRow(head, s).first;
          if (!s.containsKey(top.id)) continue;
          if (groups.isNotEmpty &&
              groups.last.$2.id == top.id &&
              prev != null &&
              prev.index == slot.index - 1) {
            groups.last.$1.add(slot.label(l));
          } else {
            groups.add(([slot.label(l)], top));
          }
          prev = slot;
        }
        if (groups.isEmpty) continue;
        final last = groups.last.$2.name ?? l.otherCategory;
        final pairs =
            groups
                .map(
                  (g) => l.quickOrderSlotPair(
                    g.$1.join('·'),
                    g.$2.name ?? l.otherCategory,
                  ),
                )
                .join(', ') +
            (korean ? objectJosa(last) : '');
        final days = weekend ? l.quickOrderWeekends : l.quickOrderWeekdays;
        out.add(
          LearnedFact(
            kind == QuickMoneyKind.expense
                ? l.quickOrderFact(days, pairs)
                : l.quickOrderFactIncome(days, pairs),
            icon: Icons.schedule_rounded,
          ),
        );
      }
    }
    return out;
  }
}

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// 날짜 버튼 옆의 빠른 날짜 칩 — 지출·수입 폼은 '오늘·어제·그제', 일정 폼은
/// '오늘·내일·모레'. 고른 날짜가 그 날이면 칩이 켜져 보인다.
class DayChips extends StatelessWidget {
  const DayChips({
    super.key,
    required this.today,
    required this.offsets,
    required this.value,
    required this.onSelected,
    this.leading,
  });

  /// 기준 오늘(시각은 보지 않는다).
  final DateTime today;

  /// 오늘에서 며칠 떨어진 날인지(-2~2).
  final List<int> offsets;

  /// 지금 고른 날짜.
  final DateTime value;

  /// 칩을 누르면 그날 0시를 넘긴다.
  final ValueChanged<DateTime> onSelected;

  /// 칩 앞에 같은 줄로 둘 것(날짜 버튼). 좁으면 칩 묶음이 통째로 다음 줄로 내려간다
  /// (칩 하나만 홀로 내려가 줄이 들쭉날쭉하지 않게).
  final Widget? leading;

  static String label(AppLocalizations l, int offset) => switch (offset) {
    -2 => l.dayBeforeYesterdayLabel,
    -1 => l.yesterdayLabel,
    0 => l.todayLabel,
    1 => l.tomorrowLabel,
    2 => l.dayAfterTomorrowLabel,
    _ => throw ArgumentError.value(offset, 'offset'),
  };

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final chips = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [for (final offset in offsets) _chip(l, offset)],
    );
    if (leading == null) return chips;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [leading!, chips],
    );
  }

  Widget _chip(AppLocalizations l, int offset) {
    final day = DateTime(today.year, today.month, today.day + offset);
    return ChoiceChip(
      label: Text(label(l, offset)),
      selected: _sameDay(value, day),
      onSelected: (_) => onSelected(day),
    );
  }
}

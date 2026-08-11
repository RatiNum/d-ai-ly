import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// TickTick 식 태스크 D-day 상태 칩 — 지남=경고, 오늘=강조, 내일/미래=중립.
/// 생 날짜 텍스트 대신 긴급도를 색으로 먼저 읽히게 한다(토큰만 사용해 다크 자동 대응).
class DueChip extends StatelessWidget {
  const DueChip({super.key, required this.scheduledDate});

  /// 'YYYY-MM-DD' 형식. null/파싱 실패면 아무것도 그리지 않는다.
  final String? scheduledDate;

  @override
  Widget build(BuildContext context) {
    final date = scheduledDate == null
        ? null
        : DateTime.tryParse(scheduledDate!);
    if (date == null) return const SizedBox.shrink();

    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final today = DateTime.now();
    // UTC 자정 기준으로 빼야 DST 타임존에서도 일수 절삭이 없다(goal_labels 와 동일 규칙).
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

    final (Color bg, Color fg, String label) = switch (days) {
      < 0 => (scheme.errorContainer, scheme.onErrorContainer, l.ddayAfter(-days)),
      0 => (scheme.primaryContainer, scheme.onPrimaryContainer, l.ddayToday),
      1 => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant, l.dueTomorrow),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant, l.ddayBefore(days)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

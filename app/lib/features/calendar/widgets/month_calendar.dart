import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// 월간 달력 그리드(일요일 시작). 날짜별 라운드 타일(테두리) + 오늘/선택/이벤트 상태.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.weekdayLabels,
    required this.eventDates,
    required this.selected,
    required this.onSelect,
    required this.onPrev,
    required this.onNext,
  });

  final DateTime month; // 해당 월의 아무 날(연/월만 사용)
  final List<String> weekdayLabels; // 일~토 표기(로케일별)
  final Set<String> eventDates; // 'YYYY-MM-DD'
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 주말 강조색(일=빨강 계열, 토=파랑 계열). 평일은 null.
  Color? _weekendColor(ColorScheme scheme, int weekdayIdx) {
    if (weekdayIdx == 0) return scheme.error;
    if (weekdayIdx == 6) return scheme.primary;
    return null;
  }

  Widget _dayCell(BuildContext context, int day, DateTime today) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final date = DateTime(month.year, month.month, day);
    final ymd = _ymd(date);
    final hasEvent = eventDates.contains(ymd);
    final isSelected =
        selected != null &&
        selected!.year == date.year &&
        selected!.month == date.month &&
        selected!.day == date.day;
    final isToday =
        today.year == date.year &&
        today.month == date.month &&
        today.day == date.day;
    final weekend = _weekendColor(scheme, date.weekday % 7);

    final textColor = isSelected
        ? scheme.onPrimary
        : (weekend ?? scheme.onSurface);

    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: Material(
        // 다크는 카드(surfaceContainerLow)보다 한 단계 밝게 해 셀 경계를 확보.
        color: isSelected
            ? scheme.primary
            : (isToday
                  ? scheme.primaryContainer.withValues(
                      alpha: isDark ? 0.45 : 0.35,
                    )
                  : (isDark ? scheme.surfaceContainerHigh : scheme.surface)),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onSelect(date),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: isSelected
                  ? null
                  : Border.all(
                      color: isToday
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(
                              alpha: isDark ? 0.9 : 0.5,
                            ),
                      width: isToday ? 1.4 : 1,
                    ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: (isToday || isSelected)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 3),
                // 이벤트 점: 없는 날도 투명 점으로 높이를 맞춰 숫자 정렬 유지.
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: !hasEvent
                        ? Colors.transparent
                        : (isSelected ? scheme.onPrimary : scheme.primary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday % 7; // 일요일 시작
    final today = DateTime.now();

    final cells = <Widget>[
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var day = 1; day <= daysInMonth; day++)
        _dayCell(context, day, today),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton.filledTonal(
                icon: const Icon(Icons.chevron_left, size: 20),
                onPressed: onPrev,
                style: IconButton.styleFrom(
                  minimumSize: const Size(34, 34),
                  padding: EdgeInsets.zero,
                ),
              ),
              Text(
                DateFormat.yMMM(
                  Localizations.localeOf(context).toString(),
                ).format(month),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              IconButton.filledTonal(
                icon: const Icon(Icons.chevron_right, size: 20),
                onPressed: onNext,
                style: IconButton.styleFrom(
                  minimumSize: const Size(34, 34),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < weekdayLabels.length; i++)
              Expanded(
                child: Center(
                  child: Text(
                    weekdayLabels[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color:
                          _weekendColor(scheme, i) ?? scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.95,
          children: cells,
        ),
      ],
    );
  }
}

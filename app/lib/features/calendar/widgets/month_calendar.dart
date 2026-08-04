import 'package:flutter/material.dart';

/// 간단한 월간 달력 그리드(일요일 시작). 이벤트 있는 날은 점 표시, 탭으로 날짜 선택.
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday % 7; // 일요일 시작
    final cells = <Widget>[];

    for (final w in weekdayLabels) {
      cells.add(Center(
        child: Text(w, style: Theme.of(context).textTheme.bodySmall),
      ));
    }
    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(month.year, month.month, day);
      final ymd = _ymd(date);
      final hasEvent = eventDates.contains(ymd);
      final isSelected = selected != null &&
          selected!.year == date.year &&
          selected!.month == date.month &&
          selected!.day == date.day;
      cells.add(GestureDetector(
        onTap: () => onSelect(date),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isSelected ? scheme.primary : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$day',
                  style: TextStyle(color: isSelected ? scheme.onPrimary : null)),
              if (hasEvent)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? scheme.onPrimary : scheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ));
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: onPrev),
            Text('${month.year}.${month.month.toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.titleMedium),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: onNext),
          ],
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1,
          children: cells,
        ),
      ],
    );
  }
}

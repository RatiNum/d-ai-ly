import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';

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
    this.onTitleTap,
    this.slideDirection = 1,
  });

  final DateTime month; // 해당 월의 아무 날(연/월만 사용)
  final List<String> weekdayLabels; // 일~토 표기(로케일별)
  final Set<String> eventDates; // 'YYYY-MM-DD'
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback? onTitleTap; // 월 타이틀 탭(연/월 점프). null 이면 기존 정적 표기.
  final int slideDirection; // 월 전환 슬라이드 방향(+1 다음 달, -1 이전 달)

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
    // 공휴일은 요일과 무관하게 일요일과 같은 빨간 숫자(네이버·구글 캘린더 관례).
    // 숫자 색만으로 충분히 구분되므로 별도 표식 점은 두지 않아 이벤트 점과의 혼동을 피함.
    final isHoliday = holidayName(ymd) != null;
    final weekend = _weekendColor(scheme, date.weekday % 7);
    final restColor = isHoliday ? scheme.error : weekend;

    final textColor = isSelected
        ? scheme.onPrimary
        : (restColor ?? scheme.onSurface);

    return Padding(
      padding: const EdgeInsets.all(2.5),
      // 선택 이동 시 채움색·테두리가 150ms 로 부드럽게 전환(iOS 캘린더식 마이크로 전환).
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          // 다크는 카드(surfaceContainerLow)보다 한 단계 밝게 해 셀 경계를 확보.
          color: isSelected
              ? scheme.primary
              : (isToday
                    ? scheme.primaryContainer.withValues(
                        alpha: isDark ? 0.45 : 0.35,
                      )
                    : (isDark ? scheme.surfaceContainerHigh : scheme.surface)),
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
        // 리플이 애니메이션 배경 위에 그려지도록 투명 Material 을 안쪽에 둠.
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelect(date),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOut,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: (isToday || isSelected)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: textColor,
                  ),
                  child: Text('$day'),
                ),
                const SizedBox(height: 3),
                // 이벤트 점: 없는 날도 투명 점으로 높이를 맞춰 숫자 정렬 유지.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOut,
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
              Builder(
                builder: (context) {
                  final title = Text(
                    DateFormat.yMMM(
                      Localizations.localeOf(context).toString(),
                    ).format(month),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  );
                  if (onTitleTap == null) return title;
                  // 타이틀 탭 → 연/월 점프(구글 캘린더식). 드롭다운 화살표로 탭 가능성을 암시.
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onTitleTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          title,
                          Icon(
                            Icons.arrow_drop_down,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  );
                },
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
        // 5주/6주 달 높이 차이는 AnimatedSize 로 완충, 월 전환은 방향성 슬라이드+페이드.
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, animation) {
              final curved = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              );
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: Offset(slideDirection * 0.15, 0),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
              );
            },
            // 이전/새 그리드를 상단 정렬로 겹쳐 전환 중 점프 방지.
            layoutBuilder: (currentChild, previousChildren) => Stack(
              alignment: Alignment.topCenter,
              children: [...previousChildren, ?currentChild],
            ),
            child: GridView.count(
              key: ValueKey('${month.year}-${month.month}'),
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 0.95,
              children: cells,
            ),
          ),
        ),
      ],
    );
  }
}

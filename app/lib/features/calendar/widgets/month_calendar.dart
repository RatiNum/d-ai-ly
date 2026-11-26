import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/theme/accent_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/utils/date_keys.dart';
import '../../../shared/widgets/holiday_dot.dart';
import '../data/event_categories.dart' show categoryTint;

/// 달력 한 칸에 보일 일정 하나 — 제목과 분류 색(없으면 기본 색).
@immutable
class MonthEvent {
  const MonthEvent(this.title, {this.color});

  final String title;
  final Color? color;
}

/// 월간 달력 그리드(일요일 시작). 날짜를 누르면 고르고, 길게 누르면 [onOpenDay] — 그날 새
/// 일정을 연다.
///
/// 11-26: 칸마다 테두리 상자에 숫자만 있어 빈 곳이 많았다. 이제 칸 테두리를 빼고 주 사이에만
/// 옅은 선을 두며, 숫자 아래에 그날 일정 제목을 분류 색 띠로 두 줄까지 보이고(넘치면 '+n'),
/// 선택한 날은 숫자에 채운 원, 오늘은 포인트 색 고리로 표시한다.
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
    this.onOpenDay,
    this.deviceDates = const {},
    this.eventsByDate = const {},
  });

  /// 날짜('YYYY-MM-DD')별로 칸에 보일 일정(시간 순). 없으면 [eventDates] 로 점만 찍는다.
  final Map<String, List<MonthEvent>> eventsByDate;

  /// 일정이 있는 주의 칸 높이 — 숫자 원 + 일정 두 줄.
  static const double cellHeight = 58;

  /// 일정이 없는 주의 칸 높이 — 숫자 원만.
  static const double emptyWeekHeight = 44;

  /// [w] 번째 주(0부터)에 칸에 보일 일정이 있는 날이 있나.
  bool _weekHasEvents(int w, int leading, int daysInMonth) {
    for (var i = w * 7; i < w * 7 + 7; i++) {
      final day = i - leading + 1;
      if (day < 1 || day > daysInMonth) continue;
      final key = ymd(DateTime(month.year, month.month, day));
      if ((eventsByDate[key]?.isNotEmpty ?? false) ||
          eventDates.contains(key) ||
          deviceDates.containsKey(key)) {
        return true;
      }
    }
    return false;
  }

  final DateTime month; // 해당 월의 아무 날(연/월만 사용)
  final List<String> weekdayLabels; // 일~토 표기(로케일별)
  final Set<String> eventDates; // 'YYYY-MM-DD'

  /// 기기 캘린더 일정이 있는 날 → 그 캘린더 색(없으면 null). 테두리 점으로 그려 앱 일정의
  /// 채운 점과 모양으로 구별한다.
  final Map<String, Color?> deviceDates;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback? onTitleTap; // 월 타이틀 탭(연/월 점프). null 이면 기존 정적 표기.
  final int slideDirection; // 월 전환 슬라이드 방향(+1 다음 달, -1 이전 달)

  /// 날짜를 두 번 누르거나 길게 눌렀다(그날 새 일정). null 이면 한 번 누르기만.
  final ValueChanged<DateTime>? onOpenDay;

  /// 공휴일 점과 숫자 사이(양옆 대칭).
  static const double _dotGap = 2;

  /// 주말 강조색(일=빨강 계열, 토=포인트 색). 평일은 null. 흑백 기본 팔레트는 primary 가
  /// 검정이라 토요일이 평일과 같아지므로 포인트 색(에메랄드)을 쓴다.
  Color? _weekendColor(
    BuildContext context,
    ColorScheme scheme,
    int weekdayIdx,
  ) {
    if (weekdayIdx == 0) return scheme.error;
    if (weekdayIdx == 6) return AccentColors.of(context).accent;
    return null;
  }

  Widget _dayCell(BuildContext context, int day, DateTime today) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final date = DateTime(month.year, month.month, day);
    final dateKey = ymd(date);
    final hasEvent = eventDates.contains(dateKey);
    final hasDevice = deviceDates.containsKey(dateKey);
    final isSelected =
        selected != null &&
        selected!.year == date.year &&
        selected!.month == date.month &&
        selected!.day == date.day;
    final isToday =
        today.year == date.year &&
        today.month == date.month &&
        today.day == date.day;
    // 공휴일은 요일과 무관하게 일요일과 같은 빨간 숫자(네이버·구글 캘린더 관례)에 더해
    // 칸 오른쪽 위에 점을 둔다 — 색만으로는 청황색약에서 토요일과 구별되지 않는다.
    // 일정 점(숫자 아래 가운데)과는 자리가 달라 섞이지 않는다.
    final holiday = holidayName(dateKey);
    final isHoliday = holiday != null;
    final weekend = _weekendColor(context, scheme, date.weekday % 7);
    final restColor = isHoliday ? scheme.error : weekend;

    final textColor = isSelected
        ? scheme.onPrimary
        : (restColor ?? scheme.onSurface);

    final accent = AccentColors.of(context);
    final events = eventsByDate[dateKey] ?? const <MonthEvent>[];
    // 두 개까지는 그대로, 더 있으면 하나만 보이고 '+n'.
    final shown = events.length <= 2 ? events : events.take(1).toList();
    final more = events.length - shown.length;
    final number = isHoliday
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(width: HolidayDot.size + _dotGap),
              Text('$day'),
              Padding(
                padding: const EdgeInsets.only(left: _dotGap, top: 2),
                child: HolidayDot(
                  key: ValueKey('holiday-dot-$dateKey'),
                  name: holiday,
                  color: isSelected ? scheme.onPrimary : null,
                ),
              ),
            ],
          )
        : Text('$day');
    return DecoratedBox(
      // 주 사이 옅은 선 — 칸마다 상자를 두르지 않는다.
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.7 : 0.5),
          ),
        ),
      ),
      child: Material(
        color: isToday && !isSelected
            ? accent.accentSoft.withValues(alpha: 0.5)
            : Colors.transparent,
        child: _DayTap(
          onTap: () => onSelect(date),
          onOpen: onOpenDay == null ? null : () => onOpenDay!(date),
          // 큰 글자에서도 칸 높이는 그대로 — 칸 안의 글자는 1.15배까지만 키운다.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 2, 2, 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOut,
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? scheme.primary : null,
                        border: isToday && !isSelected
                            ? Border.all(color: accent.accent, width: 1.4)
                            : null,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: DefaultTextStyle.merge(
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(
                                fontWeight: (isToday || isSelected)
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isToday && !isSelected
                                    ? accent.accent
                                    : textColor,
                              ),
                          child: number,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  for (final e in shown) _EventLabel(event: e),
                  if (more > 0)
                    Text(
                      AppLocalizations.of(context)!.calMoreEvents(more),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  // 제목 목록을 받지 못한 날(예전 호출)은 점만 — 앱 일정은 채운 점, 기기
                  // 캘린더 일정은 테두리 점.
                  if (events.isEmpty && (hasEvent || hasDevice))
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (hasEvent)
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: scheme.primary,
                            ),
                          ),
                        if (hasEvent && hasDevice) const SizedBox(width: 2),
                        if (hasDevice)
                          Container(
                            key: ValueKey('device-dot-$dateKey'),
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: deviceDates[dateKey] ?? scheme.outline,
                                width: 1.2,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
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
                tooltip: l.a11yPrevMonth,
                icon: const Icon(Icons.chevron_left, size: 20),
                onPressed: onPrev,
                style: IconButton.styleFrom(
                  // 시각적 크기만 34 로 줄인다. 탭 영역은 Material 기본
                  // tapTargetSize(padded)가 48x48 을 보장하므로 접근성 기준을
                  // 만족한다 — 실측으로 확인했고, accessibility_test 가 고정한다.
                  minimumSize: const Size(34, 34),
                  padding: EdgeInsets.zero,
                ),
              ),
              // 좁은 화면·큰 글자(320dp·200%)에서는 제목이 양옆 버튼을 밀어내 넘쳤다 —
              // 남는 폭 안에서만 그리고 넘치면 줄인다.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Builder(
                    builder: (context) {
                      final title = Text(
                        DateFormat.yMMM(
                          Localizations.localeOf(context).toString(),
                        ).format(month),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      );
                      if (onTitleTap == null) return title;
                      // 타이틀 탭 → 연/월 점프(구글 캘린더식). 드롭다운 화살표로 탭
                      // 가능성을 암시하고, 스크린리더에는 Semantics 로 버튼임을 알린다.
                      return Semantics(
                        button: true,
                        label: l.a11yPickMonth,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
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
                                // 순수 장식 — 스크린리더가 '화살표'를 읽을 이유가 없다.
                                ExcludeSemantics(
                                  child: Icon(
                                    Icons.arrow_drop_down,
                                    size: 18,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: l.a11yNextMonth,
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
                    style: AppType.size(Theme.of(context).textTheme.labelSmall)
                        .copyWith(
                          fontWeight: FontWeight.w600,
                          color:
                              _weekendColor(context, scheme, i) ??
                              scheme.onSurfaceVariant,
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
            // 주마다 한 줄 — 일정이 있는 주는 제목 두 줄이 들어가게 [cellHeight], 없는 주는
            // 숫자만 들어가게 [emptyWeekHeight] 로 줄여 빈 곳을 줄인다(11-26).
            child: Column(
              key: ValueKey('${month.year}-${month.month}'),
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var w = 0; w * 7 < cells.length; w++)
                  SizedBox(
                    height: _weekHasEvents(w, leading, daysInMonth)
                        ? cellHeight
                        : emptyWeekHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = w * 7; i < w * 7 + 7; i++)
                          Expanded(
                            child: i < cells.length
                                ? cells[i]
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 날짜 칸 — 누르면 [onTap](고르기), 길게 누르면 [onOpen](그날 새 일정).
class _DayTap extends StatelessWidget {
  const _DayTap({
    required this.onTap,
    required this.onOpen,
    required this.child,
  });

  final VoidCallback onTap;
  final VoidCallback? onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      onLongPress: onOpen,
      child: child,
    );
  }
}

/// 달력 칸 안의 일정 한 줄 — 왼쪽 분류 색 띠 + 옅게 칠한 바탕 + 제목.
class _EventLabel extends StatelessWidget {
  const _EventLabel({required this.event});

  final MonthEvent event;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = event.color ?? scheme.outline;
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Container(
          height: 13,
          color: categoryTint(context, c),
          child: Row(
            children: [
              Container(width: 2, color: c),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  event.title,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

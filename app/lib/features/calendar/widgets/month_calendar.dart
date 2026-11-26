import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/theme/accent_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/utils/date_keys.dart';
import '../../../shared/widgets/holiday_dot.dart';

/// 월간 달력 그리드(일요일 시작). 날짜별 라운드 타일(테두리) + 오늘/선택/이벤트 상태.
/// 날짜를 누르면 고르고, 길게 누르면 [onOpenDay] — 그날 새 일정을 연다.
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
  });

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
                    ? AccentColors.of(context).accentSoft
                    : (isDark ? scheme.surfaceContainerHigh : scheme.surface)),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: isSelected
              ? null
              : Border.all(
                  color: isToday
                      ? AccentColors.of(context).accent
                      : scheme.outlineVariant.withValues(
                          alpha: isDark ? 0.9 : 0.5,
                        ),
                  width: isToday ? 1.4 : 1,
                ),
        ),
        // 리플이 애니메이션 배경 위에 그려지도록 투명 Material 을 안쪽에 둠.
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: _DayTap(
            onTap: () => onSelect(date),
            onOpen: onOpenDay == null ? null : () => onOpenDay!(date),
            // 글자를 키워(200%) 칸을 넘칠 때만 숫자와 점을 함께 줄여 넣는다.
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOut,
                      // AnimatedDefaultTextStyle 은 물려받은 글꼴을 덮어쓴다 — 테마 글자에서 시작한다.
                      // 날짜 숫자는 본문 크기(14) — 12 로 줄였더니 칸 안에서 작게 떠 보였다.
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        fontWeight: (isToday || isSelected)
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: textColor,
                      ),
                      // 공휴일 점은 숫자 오른쪽 위 — 숫자와 함께 줄어들어 두 자리
                      // 숫자·큰 글자에서도 겹치지 않는다. 왼쪽에 같은 폭을 비워
                      // 숫자는 가운데 그대로. 낭독은 '9, 한글날' 순서.
                      child: isHoliday
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(
                                  width: HolidayDot.size + _dotGap,
                                ),
                                Text('$day'),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: _dotGap,
                                    top: 2,
                                  ),
                                  child: HolidayDot(
                                    key: ValueKey('holiday-dot-$dateKey'),
                                    name: holiday,
                                    color: isSelected ? scheme.onPrimary : null,
                                  ),
                                ),
                              ],
                            )
                          : Text('$day'),
                    ),
                    const SizedBox(height: 3),
                    // 이벤트 점: 없는 날도 투명 점으로 높이를 맞춰 숫자 정렬 유지.
                    // 기기 캘린더 일정은 옆에 테두리 점(둘 다 있으면 나란히).
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasEvent || !hasDevice)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            curve: Curves.easeOut,
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: !hasEvent
                                  ? Colors.transparent
                                  : (isSelected
                                        ? scheme.onPrimary
                                        : scheme.primary),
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
                                color: isSelected
                                    ? scheme.onPrimary
                                    : (deviceDates[dateKey] ?? scheme.outline),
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
            child: GridView.count(
              key: ValueKey('${month.year}-${month.month}'),
              crossAxisCount: 7,
              shrinkWrap: true,
              // 여백을 0 으로 못 박는다 — 비우면 GridView 가 MediaQuery 아래 여백(떠 있는
              // 입력바·탭 막대 높이, 약 170)을 제 안에 더해 달력 칸 아래가 비었다(11-26).
              padding: EdgeInsets.zero,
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

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/layout.dart';
import '../data/calendar_views.dart';
import '../../../shared/widgets/holiday_dot.dart';

/// 주·3일 뷰 — 날짜 열마다 시간 칸을 두고 일정을 시각 위치에 놓는다.
/// 시각 없는 일정은 위쪽 종일 줄. 열 머리를 탭하면 그 날을 고른다.
/// 빈 시간 칸을 누르면 그 날·그 30분 칸의 시작 시각으로 새 일정을 연다([onTapSlot]) —
/// 데스크톱에서는 마우스를 올린 빈 칸에 '+ 9:30' 이 보인다. 일정을 오른쪽 클릭하면
/// [onEventMenu].
class TimeGrid extends StatefulWidget {
  const TimeGrid({
    super.key,
    required this.days,
    required this.events,
    required this.onTapEvent,
    required this.onSelectDay,
    required this.onPrev,
    required this.onNext,
    this.selected,
    this.onTapSlot,
    this.onEventMenu,
  });

  final List<DateTime> days;
  final List<Map<String, dynamic>> events;
  final ValueChanged<Map<String, dynamic>> onTapEvent;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final DateTime? selected;

  /// 빈 시간 칸을 눌렀다 — 그 날과 30분 단위로 내린 시작 시각. null 이면 칸은 눌리지 않는다.
  final void Function(DateTime day, TimeOfDay start)? onTapSlot;

  /// 일정을 오른쪽 클릭했다 — 누른 자리(전역 좌표)에 메뉴를 띄운다.
  final void Function(Map<String, dynamic> event, Offset globalPosition)?
  onEventMenu;

  static const double hourHeight = 48;
  static const double gutter = 40;

  /// 시간 칸 안의 세로 위치 → 그 30분 칸의 시작(0시부터의 분, 0~1410).
  static int slotMinuteAt(double dy) =>
      (dy / (hourHeight / 2)).floor().clamp(0, 47) * 30;

  @override
  State<TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<TimeGrid> {
  // 처음 열 때 오전 8시 근처부터 보이게.
  final _scroll = ScrollController(
    initialScrollOffset: TimeGrid.hourHeight * 7.5,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final byDate = <String, List<Map<String, dynamic>>>{};
    for (final e in widget.events) {
      byDate.putIfAbsent((e['date'] as String?) ?? '', () => []).add(e);
    }
    final layouts = [
      for (final d in widget.days) layoutDay(byDate[ymd(d)] ?? const []),
    ];
    final today = ymd(DateTime.now());
    final first = widget.days.first;
    final last = widget.days.last;
    final md = DateFormat.MMMd(locale);
    final weekday = DateFormat.E(locale); // 날짜 칸마다 만들지 않는다
    final range = first.month == last.month
        ? '${md.format(first)} – ${last.day}'
        : '${md.format(first)} – ${md.format(last)}';

    return GestureDetector(
      // 좌우 스와이프로 앞뒤 기간(월 뷰와 같은 제스처).
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -200) widget.onNext();
        if (v > 200) widget.onPrev();
      },
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: l.a11yPrevRange,
                icon: const Icon(Icons.chevron_left),
                onPressed: widget.onPrev,
              ),
              Expanded(
                child: Text(
                  range,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: l.a11yNextRange,
                icon: const Icon(Icons.chevron_right),
                onPressed: widget.onNext,
              ),
            ],
          ),
          // 날짜 머리.
          Row(
            children: [
              const SizedBox(width: TimeGrid.gutter),
              for (final d in widget.days)
                Expanded(
                  child: InkWell(
                    onTap: () => widget.onSelectDay(d),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          // 공휴일은 요일 글자 오른쪽에 점(색만으로 알리지 않는다). 글자는
                          // 가운데에 둔 채 점만 옆에 붙인다.
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Text(
                                weekday.format(d),
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color:
                                          d.weekday == DateTime.sunday ||
                                              holidayName(ymd(d)) != null
                                          ? scheme.error
                                          : scheme.onSurfaceVariant,
                                    ),
                              ),
                              if (holidayName(ymd(d)) case final name?)
                                Positioned(
                                  top: 1,
                                  right: -HolidayDot.size - 2,
                                  // 보이기만 — 낭독은 날짜 숫자 뒤(아래)에서 이름을 읽는다.
                                  child: ExcludeSemantics(
                                    child: HolidayDot(
                                      key: ValueKey('holiday-dot-${ymd(d)}'),
                                      name: name,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: ymd(d) == today
                                ? BoxDecoration(
                                    color: scheme.primary,
                                    shape: BoxShape.circle,
                                  )
                                : null,
                            child: Text(
                              '${d.day}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: ymd(d) == today
                                    ? scheme.onPrimary
                                    : scheme.onSurface,
                              ),
                            ),
                          ),
                          if (holidayName(ymd(d)) case final name?)
                            Semantics(
                              label: name,
                              child: const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          // 종일 줄 — 종일 일정이 하나라도 있을 때만.
          if (layouts.any((x) => x.allDay.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: TimeGrid.gutter,
                    child: Text(
                      l.calAllDay,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  for (final x in layouts)
                    Expanded(
                      child: Column(
                        children: [
                          for (final e in x.allDay)
                            _Chip(
                              title: (e['title'] as String?) ?? '',
                              onTap: () => widget.onTapEvent(e),
                              onSecondaryTapUp: widget.onEventMenu == null
                                  ? null
                                  : (d) => widget.onEventMenu!(
                                      e,
                                      d.globalPosition,
                                    ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          Divider(height: 1, color: scheme.outlineVariant),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              // 입력바·탭바 독이 본문 위에 떠 있어, 여백이 없으면 21시 이후 줄이 독에 가린다.
              padding: EdgeInsets.only(bottom: listBottomPadding(context)),
              child: SizedBox(
                height: TimeGrid.hourHeight * 24,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: TimeGrid.gutter,
                      child: Stack(
                        children: [
                          for (var h = 1; h < 24; h++)
                            Positioned(
                              top: h * TimeGrid.hourHeight - 7,
                              left: 0,
                              right: 4,
                              child: Text(
                                '$h',
                                textAlign: TextAlign.right,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < widget.days.length; i++)
                      Expanded(
                        child: _DayColumn(
                          day: widget.days[i],
                          blocks: layouts[i].blocks,
                          isToday: ymd(widget.days[i]) == today,
                          onTapEvent: widget.onTapEvent,
                          onTapSlot: widget.onTapSlot,
                          onEventMenu: widget.onEventMenu,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatefulWidget {
  const _DayColumn({
    required this.day,
    required this.blocks,
    required this.isToday,
    required this.onTapEvent,
    this.onTapSlot,
    this.onEventMenu,
  });

  final DateTime day;
  final List<GridBlock> blocks;
  final bool isToday;
  final ValueChanged<Map<String, dynamic>> onTapEvent;
  final void Function(DateTime day, TimeOfDay start)? onTapSlot;
  final void Function(Map<String, dynamic> event, Offset globalPosition)?
  onEventMenu;

  @override
  State<_DayColumn> createState() => _DayColumnState();
}

class _DayColumnState extends State<_DayColumn> {
  /// 마우스가 올라간 빈 30분 칸의 시작(분). 일정이 있는 칸이나 밖이면 null.
  int? _hover;

  bool _covered(int minute) =>
      widget.blocks.any((b) => b.start < minute + 30 && b.end > minute);

  void _hoverAt(double dy) {
    final m = TimeGrid.slotMinuteAt(dy);
    final next = _covered(m) ? null : m;
    if (next != _hover) setState(() => _hover = next);
  }

  void _tapAt(double dy) {
    final m = TimeGrid.slotMinuteAt(dy);
    setState(() => _hover = null);
    widget.onTapSlot?.call(
      widget.day,
      TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const hh = TimeGrid.hourHeight;
    final hover = _hover;
    final column = LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return Container(
          decoration: BoxDecoration(
            color: widget.isToday
                ? scheme.primary.withValues(alpha: 0.04)
                : null,
            border: Border(left: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Stack(
            children: [
              for (var h = 1; h < 24; h++)
                Positioned(
                  top: h * hh,
                  left: 0,
                  right: 0,
                  child: Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
              if (hover != null)
                Positioned(
                  top: hover / 60 * hh + 1,
                  height: hh / 2 - 2,
                  left: 2,
                  right: 2,
                  child: IgnorePointer(child: _SlotHint(minute: hover)),
                ),
              for (final b in widget.blocks)
                Positioned(
                  top: b.start / 60 * hh + 1,
                  height: ((b.end - b.start) / 60 * hh - 2).clamp(14, 24 * hh),
                  left: w / b.lanes * b.lane + 1,
                  width: w / b.lanes - 2,
                  child: _Block(
                    title: (b.event['title'] as String?) ?? '',
                    time: b.event['time'] as String?,
                    onTap: () => widget.onTapEvent(b.event),
                    onSecondaryTapUp: widget.onEventMenu == null
                        ? null
                        : (d) => widget.onEventMenu!(b.event, d.globalPosition),
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (widget.onTapSlot == null) return column;
    // 일정 블록은 제 탭을 먼저 가져간다 — 빈 자리를 누를 때만 새 일정.
    return MouseRegion(
      cursor: hover == null ? MouseCursor.defer : SystemMouseCursors.click,
      onHover: (e) => _hoverAt(e.localPosition.dy),
      onExit: (_) {
        if (_hover != null) setState(() => _hover = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _tapAt(d.localPosition.dy),
        child: column,
      ),
    );
  }
}

/// 마우스를 올린 빈 칸 — '+ 9:30'(누르면 이 시각으로 새 일정).
class _SlotHint extends StatelessWidget {
  const _SlotHint({required this.minute});

  final int minute;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = '${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 14, color: scheme.primary),
              Text(
                label,
                style: AppType.size(
                  Theme.of(context).textTheme.labelSmall,
                ).copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({
    required this.title,
    required this.time,
    required this.onTap,
    this.onSecondaryTapUp,
  });

  final String title;
  final String? time;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onSecondaryTapUp: onSecondaryTapUp,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          child: Text(
            time == null ? title : '$time $title',
            overflow: TextOverflow.fade,
            style: AppType.size(Theme.of(context).textTheme.labelSmall)
                .copyWith(
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: scheme.onPrimaryContainer,
                ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.title,
    required this.onTap,
    this.onSecondaryTapUp,
  });

  final String title;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(1, 0, 1, 2),
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: InkWell(
          onTap: onTap,
          onSecondaryTapUp: onSecondaryTapUp,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.size(
                  Theme.of(context).textTheme.labelSmall,
                ).copyWith(color: scheme.onSecondaryContainer),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

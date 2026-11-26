import 'dart:math' show max, min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/layout.dart';
import '../data/calendar_views.dart';
import '../device/device_event_rows.dart';
import '../../../shared/widgets/holiday_dot.dart';

/// 주·3일 뷰 — 날짜 열마다 시간 칸을 두고 일정을 시각 위치에 놓는다.
/// 시각 없는 일정은 위쪽 종일 줄. 열 머리를 탭하면 그 날을 고른다.
/// 빈 시간 칸을 누르면 그 날·그 30분 칸의 시작 시각으로 새 일정을 연다([onTapSlot]).
/// 빈 칸을 길게 눌러 위아래로 끌면 범위를 골라 그 시작·끝으로 연다([onSelectRange]).
/// 일정을 길게 눌렀다 그대로 놓으면 [onLongPressEvent], 끌어다 놓으면 [onMoveEvent].
/// 기기 캘린더 일정은 테두리 블록(캘린더 색 띠)으로 그리고 읽기 전용이다 — 누르거나 길게
/// 눌렀다 놓으면 [onTapEvent](상세), 끌어 옮기거나 [onLongPressEvent] 시트는 없다.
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
    this.onLongPressEvent,
    this.onSelectRange,
    this.onMoveEvent,
    this.headerAction,
    this.now,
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

  /// 일정을 길게 눌렀다 — 수정·삭제 시트를 띄운다.
  final ValueChanged<Map<String, dynamic>>? onLongPressEvent;

  /// 빈 칸을 길게 눌러 끌어 범위를 골랐다 — 그 날과 시작·끝 시각(30분 칸 단위). 끌지 않고
  /// 놓으면 누른 칸 하나(30분)다. null 이면 길게 눌러도 아무 일 없다.
  final void Function(DateTime day, TimeOfDay start, TimeOfDay end)?
  onSelectRange;

  /// 일정 블록을 끌어다 놓았다 — 새 날과 새 시작 시각. 길이는 부르는 쪽이 그대로 둔다.
  /// null 이면 블록은 끌리지 않는다(길게 누르면 바로 [onLongPressEvent]).
  final void Function(
    Map<String, dynamic> event,
    DateTime day,
    TimeOfDay start,
  )?
  onMoveEvent;

  /// 기간 머리 오른쪽 끝의 버튼(지난주 일정 가져오기). null 이면 없다.
  final Widget? headerAction;

  /// 처음 열 때 기준으로 삼을 지금 시각. null 이면 [timeGridClock](기기 시각).
  final DateTime? now;

  /// 처음 열 때 맨 위에 둘 시각 — 지금보다 이만큼(시간) 앞. 17:00 이면 15:30 부터 보인다.
  static const double leadHours = 1.5;

  /// 처음 열 때의 스크롤 위치. 지금 시각 [leadHours] 앞을 맨 위에 두되, 밤늦게는 격자 끝
  /// ([maxOffset])에서 멈춰 빈 아래 여백만 보이지 않게 한다(2026-11-26, 예전엔 늘 7:30).
  static double initialOffset(DateTime now, {required double maxOffset}) {
    final hours = now.hour + now.minute / 60 - leadHours;
    return (hours * hourHeight).clamp(0, max(0, maxOffset)).toDouble();
  }

  static const double hourHeight = 48;
  static const double gutter = 40;

  /// 옮길 때 시작 시각이 붙는 단위(분). 원래 시작에서 이만큼씩 움직여 10:15 같은
  /// 시작도 제 분을 지킨다.
  static const int moveStep = 15;

  /// 시간 칸 안의 세로 위치 → 그 30분 칸의 시작(0시부터의 분, 0~1410).
  static int slotMinuteAt(double dy) =>
      (dy / (hourHeight / 2)).floor().clamp(0, 47) * 30;

  /// 세로 위치 → 0시부터의 분(0~1440).
  static int minuteAt(double dy) =>
      (dy / hourHeight * 60).round().clamp(0, 24 * 60);

  /// 폭 [w] 인 열 안에서 블록이 차지하는 자리(그리기와 누른 자리 판정이 같이 쓴다).
  static Rect blockRect(GridBlock b, double w) => Rect.fromLTWH(
    w / b.lanes * b.lane + 1,
    b.start / 60 * hourHeight + 1,
    w / b.lanes - 2,
    ((b.end - b.start) / 60 * hourHeight - 2).clamp(14, 24 * hourHeight),
  );

  @override
  State<TimeGrid> createState() => _TimeGridState();
}

/// 길게 눌러 진행 중인 제스처. [block] 이 있으면 일정 옮기기, 없으면 빈 칸의 범위 고르기.
class _Drag {
  _Drag.range(this.col, int slot)
    : block = null,
      pressed = slot,
      toCol = col,
      toMinute = slot;

  _Drag.move(this.col, GridBlock this.block, this.pressed)
    : toCol = col,
      toMinute = block.start;

  /// 누른 열.
  final int col;

  /// 옮기는 일정. null 이면 범위 고르기.
  final GridBlock? block;

  /// 누른 자리(분) — 범위면 그 30분 칸의 시작, 옮기기면 손가락 위치.
  final int pressed;

  /// 지금 손가락이 있는 열(범위 고르기는 누른 열에 머문다).
  int toCol;

  /// 범위: 손가락 아래 칸의 시작. 옮기기: 새 시작.
  int toMinute;

  int get length => block == null ? 0 : block!.end - block!.start;

  /// 범위 고르기의 시작·끝(분). 위로 끌어도 시작이 앞이다.
  (int, int) get range => (min(pressed, toMinute), max(pressed, toMinute) + 30);

  bool get moved => block != null && (toCol != col || toMinute != block!.start);
}

/// 옮기는 중 새 자리에 보이는 블록.
typedef _Ghost = ({int start, int end, String title});

String _mm(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// 분 → 시각. 자정(1440)은 TimeOfDay 로 나타낼 수 없어 23:59.
TimeOfDay _time(int m) => m >= 24 * 60
    ? const TimeOfDay(hour: 23, minute: 59)
    : TimeOfDay(hour: m ~/ 60, minute: m % 60);

/// 시간표를 처음 열 때 기준으로 삼는 시계. 테스트는 test/flutter_test_config.dart 에서
/// 고정한다 — 지금 시각을 따르면 칸 자리를 누르는 테스트가 도는 시각마다 달라진다.
@visibleForTesting
DateTime Function() timeGridClock = DateTime.now;

class _TimeGridState extends State<TimeGrid> {
  // 처음 열 때 지금 시각 조금 앞부터 보이게 — 보이는 높이를 알아야 밤늦게 끝을 넘지 않으므로
  // 시간 칸을 처음 그릴 때 만든다.
  ScrollController? _scroll;

  ScrollController _scrollFor(double viewport, double bottomPad) =>
      _scroll ??= ScrollController(
        initialScrollOffset: TimeGrid.initialOffset(
          widget.now ?? timeGridClock(),
          maxOffset: TimeGrid.hourHeight * 24 + bottomPad - viewport,
        ),
      );

  _Drag? _drag;

  /// 길게 누른 기기 캘린더 일정 — 놓으면 누르기와 같이 상세를 연다(들지 않는다).
  Map<String, dynamic>? _pressedDevice;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  double _colWidth(double width) =>
      (width - TimeGrid.gutter) / widget.days.length;

  int _colAt(double dx, double colW) =>
      ((dx - TimeGrid.gutter) / colW).floor().clamp(0, widget.days.length - 1);

  void _startDrag(
    LongPressStartDetails d,
    double width,
    List<({List<GridBlock> blocks, List<Map<String, dynamic>> allDay})> layouts,
  ) {
    final p = d.localPosition;
    if (p.dx < TimeGrid.gutter) return; // 시간 눈금
    final colW = _colWidth(width);
    final col = _colAt(p.dx, colW);
    final local = Offset(p.dx - TimeGrid.gutter - col * colW, p.dy);
    GridBlock? hit;
    for (final b in layouts[col].blocks) {
      // 위에 그린(뒤의) 블록이 먼저다.
      if (TimeGrid.blockRect(b, colW).contains(local)) hit = b;
    }
    if (hit == null) {
      if (widget.onSelectRange == null) return;
      _drag = _Drag.range(col, TimeGrid.slotMinuteAt(p.dy));
    } else {
      // 기기 캘린더 일정은 읽기 전용 — 들어 옮기지도, 수정·삭제 시트를 띄우지도 않는다.
      if (isDeviceEvent(hit.event)) {
        _pressedDevice = hit.event;
        return;
      }
      if (widget.onMoveEvent == null && widget.onLongPressEvent == null) return;
      _drag = _Drag.move(col, hit, TimeGrid.minuteAt(p.dy));
    }
    HapticFeedback.selectionClick();
    setState(() {});
  }

  void _updateDrag(LongPressMoveUpdateDetails d, double width) {
    final drag = _drag;
    if (drag == null) return;
    final p = d.localPosition;
    final block = drag.block;
    if (block == null) {
      final m = TimeGrid.slotMinuteAt(p.dy);
      if (m != drag.toMinute) setState(() => drag.toMinute = m);
      return;
    }
    if (widget.onMoveEvent == null) return; // 끌 수 없으면 길게 누르기만(시트)
    final delta = TimeGrid.minuteAt(p.dy) - drag.pressed;
    final snapped = (delta / TimeGrid.moveStep).round() * TimeGrid.moveStep;
    final start = (block.start + snapped).clamp(0, 24 * 60 - drag.length);
    final col = _colAt(p.dx, _colWidth(width));
    if (col == drag.toCol && start == drag.toMinute) return;
    setState(() {
      drag.toCol = col;
      drag.toMinute = start;
    });
  }

  void _endDrag() {
    final device = _pressedDevice;
    if (device != null) {
      _pressedDevice = null;
      widget.onTapEvent(device);
      return;
    }
    final drag = _drag;
    if (drag == null) return;
    setState(() => _drag = null);
    final block = drag.block;
    if (block == null) {
      final (s, e) = drag.range;
      widget.onSelectRange!(widget.days[drag.col], _time(s), _time(e));
    } else if (drag.moved) {
      widget.onMoveEvent!(
        block.event,
        widget.days[drag.toCol],
        _time(drag.toMinute),
      );
    } else {
      widget.onLongPressEvent?.call(block.event);
    }
  }

  void _cancelDrag() {
    _pressedDevice = null;
    if (_drag != null) setState(() => _drag = null);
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
    final drag = _drag;
    final lifted = drag?.block;
    final ghost = lifted == null || !drag!.moved
        ? null
        : (
            start: drag.toMinute,
            end: drag.toMinute + drag.length,
            title: (lifted.event['title'] as String?) ?? '',
          );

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
              ?widget.headerAction,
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
          // 종일 줄 — 종일 일정이 하나라도 있을 때만. 시각이 없어 끌어 옮기지는 않는다.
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
                            if (isDeviceEvent(e))
                              _DeviceChip(
                                key: ValueKey('device-chip-${e['id']}'),
                                title: (e['title'] as String?) ?? '',
                                stripe: deviceCalendarColor(e),
                                onTap: () => widget.onTapEvent(e),
                              )
                            else
                              _Chip(
                                title: (e['title'] as String?) ?? '',
                                onTap: () => widget.onTapEvent(e),
                                onLongPress: widget.onLongPressEvent == null
                                    ? null
                                    : () => widget.onLongPressEvent!(e),
                              ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          Divider(height: 1, color: scheme.outlineVariant),
          Expanded(
            child: LayoutBuilder(
              builder: (context, viewport) => SingleChildScrollView(
                controller: _scrollFor(
                  viewport.maxHeight,
                  listBottomPadding(context),
                ),
                // 입력바·탭바 독이 본문 위에 떠 있어, 여백이 없으면 21시 이후 줄이 독에 가린다.
                padding: EdgeInsets.only(bottom: listBottomPadding(context)),
                child: LayoutBuilder(
                  builder: (context, c) => GestureDetector(
                    // 길게 누르기는 격자 전체가 받는다 — 블록을 들어 다른 날 열로 옮기고,
                    // 빈 칸은 범위를 고른다. 블록의 탭은 블록이 먼저 가져간다.
                    behavior: HitTestBehavior.opaque,
                    onLongPressStart: (d) => _startDrag(d, c.maxWidth, layouts),
                    onLongPressMoveUpdate: (d) => _updateDrag(d, c.maxWidth),
                    onLongPressEnd: (_) => _endDrag(),
                    onLongPressCancel: _cancelDrag,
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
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
                                range:
                                    drag != null &&
                                        lifted == null &&
                                        drag.col == i
                                    ? drag.range
                                    : null,
                                ghost: ghost != null && drag!.toCol == i
                                    ? ghost
                                    : null,
                                liftedId: ghost == null
                                    ? null
                                    : lifted!.event['id'] as int?,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.blocks,
    required this.isToday,
    required this.onTapEvent,
    this.onTapSlot,
    this.range,
    this.ghost,
    this.liftedId,
  });

  final DateTime day;
  final List<GridBlock> blocks;
  final bool isToday;
  final ValueChanged<Map<String, dynamic>> onTapEvent;
  final void Function(DateTime day, TimeOfDay start)? onTapSlot;

  /// 고르는 중인 범위(분) — 이 열에 칠한다.
  final (int, int)? range;

  /// 옮기는 중 새 자리 — 이 열에 그린다.
  final _Ghost? ghost;

  /// 옮기는 중인 일정 — 원래 블록은 흐리게 둔다.
  final int? liftedId;

  void _tapAt(double dy) {
    final m = TimeGrid.slotMinuteAt(dy);
    onTapSlot?.call(day, TimeOfDay(hour: m ~/ 60, minute: m % 60));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const hh = TimeGrid.hourHeight;
    final column = LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return Container(
          decoration: BoxDecoration(
            color: isToday ? scheme.primary.withValues(alpha: 0.04) : null,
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
              for (final b in blocks)
                Positioned.fromRect(
                  rect: TimeGrid.blockRect(b, w),
                  child: isDeviceEvent(b.event)
                      ? _DeviceBlock(
                          key: ValueKey('device-block-${b.event['id']}'),
                          title: (b.event['title'] as String?) ?? '',
                          time: b.event['time'] as String?,
                          stripe: deviceCalendarColor(b.event),
                          onTap: () => onTapEvent(b.event),
                        )
                      : Opacity(
                          opacity: liftedId != null && b.event['id'] == liftedId
                              ? 0.35
                              : 1,
                          child: _Block(
                            title: (b.event['title'] as String?) ?? '',
                            time: b.event['time'] as String?,
                            onTap: () => onTapEvent(b.event),
                          ),
                        ),
                ),
              if (range case (final s, final e)?)
                Positioned(
                  top: s / 60 * hh,
                  left: 0,
                  right: 0,
                  height: (e - s) / 60 * hh,
                  child: _RangeHighlight(label: '${_mm(s)}–${_mm(e)}'),
                ),
              if (ghost case final g?)
                Positioned(
                  top: g.start / 60 * hh + 1,
                  left: 1,
                  right: 1,
                  height: ((g.end - g.start) / 60 * hh - 2).clamp(14, 24 * hh),
                  child: _GhostBlock(
                    label: '${_mm(g.start)}–${_mm(g.end)} ${g.title}',
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (onTapSlot == null) return column;
    // 일정 블록은 제 탭을 먼저 가져간다 — 빈 자리를 누를 때만 새 일정.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _tapAt(d.localPosition.dy),
      child: column,
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.time, required this.onTap});

  final String title;
  final String? time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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

/// 기기 캘린더 일정 블록 — 채우지 않은 테두리 블록, 왼쪽에 캘린더 색 띠. 누르면 상세
/// (길게 누르기는 격자가 받아 놓을 때 상세를 연다).
class _DeviceBlock extends StatelessWidget {
  const _DeviceBlock({
    super.key,
    required this.title,
    required this.time,
    required this.stripe,
    required this.onTap,
  });

  final String title;
  final String? time;
  final Color? stripe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: stripe ?? scheme.outline),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                child: Text(
                  time == null ? title : '$time $title',
                  overflow: TextOverflow.fade,
                  style: AppType.size(Theme.of(context).textTheme.labelSmall)
                      .copyWith(
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 기기 캘린더의 종일 일정 칩 — 테두리만, 왼쪽에 캘린더 색 띠. 누르거나 길게 누르면 상세.
class _DeviceChip extends StatelessWidget {
  const _DeviceChip({
    super.key,
    required this.title,
    required this.stripe,
    required this.onTap,
  });

  final String title;
  final Color? stripe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(1, 0, 1, 2),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xs),
          side: BorderSide(color: scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3, color: stripe ?? scheme.outline),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 2,
                    ),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.size(
                        Theme.of(context).textTheme.labelSmall,
                      ).copyWith(color: scheme.onSurface),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 길게 눌러 고르는 중인 범위 — 손가락 아래에서만 보이는 표시라 낭독에서 뺀다.
class _RangeHighlight extends StatelessWidget {
  const _RangeHighlight({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.18),
          border: Border.all(color: scheme.primary),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        alignment: Alignment.topLeft,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.fade,
          softWrap: false,
          style: AppType.size(
            Theme.of(context).textTheme.labelSmall,
          ).copyWith(fontWeight: FontWeight.w700, color: scheme.primary),
        ),
      ),
    );
  }
}

/// 옮기는 중 새 자리에 뜨는 블록 — 새 시각을 적어 놓을 자리를 알린다.
class _GhostBlock extends StatelessWidget {
  const _GhostBlock({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.85),
          border: Border.all(color: scheme.primary),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        alignment: Alignment.topLeft,
        child: Text(
          label,
          overflow: TextOverflow.fade,
          style: AppType.size(Theme.of(context).textTheme.labelSmall).copyWith(
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: scheme.onPrimary,
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.title, required this.onTap, this.onLongPress});

  final String title;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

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
          onLongPress: onLongPress,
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

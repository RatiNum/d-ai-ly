import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/clock_provider.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../device/device_calendar_provider.dart';
import '../device/device_event_rows.dart';
import '../device/device_event_view.dart';
import '../widgets/event_actions.dart';
import '../widgets/event_form.dart';
import '../widgets/month_calendar.dart';
import '../widgets/recurring_event_card.dart';
import '../widgets/week_copy_sheet.dart';
import '../../../shared/layout.dart';
import '../../../shared/view_toggle.dart';
import '../../../providers/view_mode_provider.dart';
import '../data/calendar_views.dart';
import '../widgets/time_grid.dart';
import '../../menu/widgets/app_menu.dart';
import '../../onboarding/coach/coach_tour.dart';
import '../widgets/event_categories_sheet.dart';
import '../data/event_categories.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _month = DateTime.now();
  DateTime _selected = DateTime.now();
  int _navDir = 1; // 월 전환 슬라이드 방향(+1 다음, -1 이전)

  /// 기기 캘린더 앱에서 일정을 바꾸고 돌아오면 기기 일정을 다시 읽는다.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(deviceEventsProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _goPrevMonth() => setState(() {
    _navDir = -1;
    _month = DateTime(_month.year, _month.month - 1);
  });

  void _goNextMonth() => setState(() {
    _navDir = 1;
    _month = DateTime(_month.year, _month.month + 1);
  });

  /// 주·3일 뷰의 앞뒤 이동 — 선택일을 기간만큼 옮기고 월도 따라간다.
  void _shiftDays(int days) => setState(() {
    _navDir = days < 0 ? -1 : 1;
    _selected = _selected.add(Duration(days: days));
    _month = _selected;
  });

  /// 오늘로 점프(구글 캘린더 Today 버튼).
  void _jumpToToday() {
    final now = DateTime.now();
    setState(() {
      _navDir = now.isBefore(_month) ? -1 : 1;
      _month = now;
      _selected = now;
    });
  }

  /// 월 타이틀 탭 → 연/월 점프 피커.
  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _selected,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked == null) return;
    setState(() {
      _navDir = picked.isBefore(_month) ? -1 : 1;
      _month = picked;
      _selected = picked;
    });
  }

  @override
  Widget build(BuildContext context) {
    // 오늘 표시는 지금 시각으로 그린다. 오늘을 보고 있었으면 자정에 새 오늘로 따라간다.
    final today = ref.watch(currentDayProvider);
    ref.listen(currentDayProvider, (prev, next) {
      if (prev == null || !_sameDay(_selected, prev)) return;
      setState(() {
        if (_month.year == prev.year && _month.month == prev.month) {
          _month = next;
        }
        _selected = next;
      });
    });
    final events = ref.watch(calendarEventsProvider);
    // 기기 캘린더 일정(보기 설정이 꺼져 있으면 빈 목록). 읽기 전용이고 DB 에 넣지 않는다.
    final deviceRows =
        ref
            .watch(
              deviceEventsProvider(
                deviceEventRange(
                  month: _month,
                  selected: _selected,
                  today: today,
                ),
              ),
            )
            .valueOrNull ??
        const <Map<String, dynamic>>[];
    final view = ref.watch(calendarViewProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        // 오늘로 이동은 이름과 설명이 붙은 메뉴로. 사진과 추가(+)는 어느 탭에서나 같은 아래
        // 입력바의 버튼이 한다(11-26, 탭마다 따로 있던 입구를 하나로).
        leadingWidth: AppMenuButton.leadingWidth,
        leading: AppMenuButton(
          title: l.calTitle,
          items: [
            AppMenuItem(
              id: 'today',
              icon: Icons.today,
              label: l.calJumpToday,
              description: l.menuTodayDesc,
              onSelected: _jumpToToday,
            ),
            AppMenuItem(
              id: 'categories',
              icon: Icons.palette_outlined,
              label: l.catTitle,
              description: l.menuCatDesc,
              onSelected: () => EventCategoriesSheet.show(context),
            ),
          ],
        ),
        title: Text(l.calTitle),
      ),
      body: Column(
        children: [
          // 위아래 여백은 토글의 48dp 누름 자리 안쪽 여백(4)이 대신한다.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            // 화면 짚어 주기가 '보는 방식 바꾸기'로 밝히는 자리.
            child: CoachAnchor(
              id: 'calendar.view',
              child: ViewToggle<CalendarView>(
                value: view,
                options: [
                  (CalendarView.month, Icons.calendar_view_month, l.viewMonth),
                  (CalendarView.week, Icons.view_week_outlined, l.viewWeek),
                  (
                    CalendarView.threeDay,
                    Icons.view_column_outlined,
                    l.viewThreeDay,
                  ),
                  (CalendarView.list, Icons.view_agenda_outlined, l.viewList),
                ],
                onChanged: (v) =>
                    ref.read(calendarViewProvider.notifier).set(v),
              ),
            ),
          ),
          // 몇 주째 같은 요일·시각에 넣은 일정이 보이면 매주 반복으로 바꿀지 묻는 카드.
          // 주·3일 격자에서는 격자 위에 자리가 있을 때만(RecurringEventCardOverGrid).
          if (view == CalendarView.month || view == CalendarView.list)
            const RecurringEventCard(),
          Expanded(
            child: events.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    keepAll(l.loadFailed('$e')),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              data: (list) {
                final device = visibleDeviceRows(list, deviceRows);
                final all = device.isEmpty ? list : [...list, ...device];
                // 일정 분류 색(업무·약속 …). 기기 캘린더 일정은 그 캘린더 색.
                final categories = ref.watch(eventCategoriesProvider);
                Color? colorOf(Map<String, dynamic> e) => isDeviceEvent(e)
                    ? deviceCalendarColor(e)
                    : categoryOf(e, categories)?.color;
                if (view == CalendarView.week ||
                    view == CalendarView.threeDay) {
                  final week = view == CalendarView.week;
                  final days = visibleDays(week: week, selected: _selected);
                  final grid = TimeGrid(
                    days: days,
                    events: all,
                    selected: _selected,
                    colorOf: colorOf,
                    // 보이는 날들의 지난주 일정을 같은 요일·시각으로(앱 일정만).
                    // 아이콘만으로는 뜻을 몰랐다(11-30 사용자 테스트) — 글자를 붙인다.
                    headerAction: _WeekCopyButton(
                      onPressed: () =>
                          WeekCopySheet.show(context, days: days, events: list),
                    ),
                    // 기기 캘린더 일정은 읽기 전용 — 상세 시트만.
                    onTapEvent: (e) => isDeviceEvent(e)
                        ? showDeviceEventSheet(context, e)
                        : editEventWithDelete(context, e),
                    onSelectDay: (d) => setState(() => _selected = d),
                    onPrev: () => _shiftDays(week ? -7 : -3),
                    onNext: () => _shiftDays(week ? 7 : 3),
                    // 빈 칸을 누르면 그 날·그 시각으로 새 일정(끝은 1시간 뒤).
                    onTapSlot: (day, start) => EventFormSheet.show(
                      context,
                      initialDate: day,
                      initialTime: start,
                    ),
                    // 길게 눌러 끌어 고른 범위는 그 시작·끝 그대로.
                    onSelectRange: (day, start, end) => EventFormSheet.show(
                      context,
                      initialDate: day,
                      initialTime: start,
                      initialEndTime: end,
                    ),
                    onLongPressEvent: (e) {
                      if (!isDeviceEvent(e)) _showEventSheet(context, e);
                    },
                    // 블록을 끌어다 놓으면 그 날·그 시각으로(길이는 그대로).
                    onMoveEvent: (e, day, start) {
                      if (isDeviceEvent(e)) return;
                      moveEventWithUndo(
                        context,
                        e,
                        date: ymd(day),
                        start: start,
                        message: l.calMoved,
                      );
                    },
                  );
                  return RecurringEventCardOverGrid(grid: grid);
                }
                if (view == CalendarView.list) {
                  return _Agenda(events: all);
                }
                final eventDates = {
                  for (final e in list) (e['date'] as String? ?? ''),
                };
                // 칸마다 그날 일정 제목과 분류 색(시간 순, 기기 일정은 뒤에).
                final eventsByDate = <String, List<MonthEvent>>{};
                // 종일 일정이 먼저, 그다음 시각 순(하루 목록과 같은 순서).
                final ordered = [...all]
                  ..sort((a, b) {
                    final ta = a['time'] as String?;
                    final tb = b['time'] as String?;
                    if (ta == tb) return 0;
                    if (ta == null) return -1;
                    if (tb == null) return 1;
                    return ta.compareTo(tb);
                  });
                for (final e in ordered) {
                  eventsByDate
                      .putIfAbsent(e['date'] as String? ?? '', () => [])
                      .add(
                        MonthEvent(
                          e['title'] as String? ?? '',
                          color: colorOf(e),
                        ),
                      );
                }
                // 기기 일정이 있는 날 → 그날 첫 기기 일정의 캘린더 색(테두리 점).
                final deviceDates = <String, Color?>{};
                for (final e in device) {
                  deviceDates.putIfAbsent(
                    e['date'] as String? ?? '',
                    () => deviceCalendarColor(e),
                  );
                }
                final selYmd = ymd(_selected);
                final dayEvents = insertByTime(
                  list.where((e) => e['date'] == selYmd).toList(),
                  device.where((e) => e['date'] == selYmd),
                );
                return ListView(
                  padding: EdgeInsets.only(bottom: listBottomPadding(context)),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      // 좌우 스와이프로 월 전환(시스템 캘린더 공통 제스처).
                      child: GestureDetector(
                        onHorizontalDragEnd: (details) {
                          final v = details.primaryVelocity ?? 0;
                          if (v < -200) {
                            _goNextMonth();
                          } else if (v > 200) {
                            _goPrevMonth();
                          }
                        },
                        child: Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                            child: MonthCalendar(
                              month: _month,
                              weekdayLabels: l.weekdaysNarrow.split(','),
                              eventDates: eventDates,
                              deviceDates: deviceDates,
                              eventsByDate: eventsByDate,
                              selected: _selected,
                              onSelect: (d) => setState(() => _selected = d),
                              onPrev: _goPrevMonth,
                              onNext: _goNextMonth,
                              onTitleTap: _pickMonth,
                              slideDirection: _navDir,
                              // 두 번 누르기·길게 누르기 → 그날 새 일정.
                              onOpenDay: (d) {
                                setState(() => _selected = d);
                                EventFormSheet.show(context, initialDate: d);
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Row(
                        children: [
                          // 오늘이면 '오늘' 칩으로 시점을 즉시 인지시킴.
                          if (_sameDay(_selected, DateTime.now())) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                              ),
                              child: Text(
                                l.calTodayLabel,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onPrimaryContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          // 선택일이 공휴일이면 이름 칩으로 즉시 인지시킴(빨간 날 이유 노출).
                          if (holidayName(selYmd) != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                              ),
                              child: Text(
                                holidayName(selYmd)!,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          // ISO 'YYYY-MM-DD' 대신 사람 친화 표기('8월 11일 (화)').
                          Flexible(
                            child: Text(
                              DateFormat.MMMEd(
                                Localizations.localeOf(context).toString(),
                              ).format(_selected),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (dayEvents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          children: [
                            Icon(
                              Icons.event_available,
                              size: 36,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.55),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              keepAll(l.calDayEmpty),
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            // 빈 날에서 바로 등록 유도 — 선택일이 폼에 미리 채워짐.
                            TextButton.icon(
                              icon: const Icon(Icons.add, size: 18),
                              label: Text(l.calAddForDay),
                              onPressed: () => EventFormSheet.show(
                                context,
                                initialDate: _selected,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final e in dayEvents) _eventRow(e),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 목록 뷰의 날짜 머리: '오늘 · 10월 9일 (금) · 한글날'. 공휴일은 이름까지 적는다.
/// 목록은 날마다 부르므로 [format] 으로 한 번 만든 형식을 넘긴다.
@visibleForTesting
String agendaDayTitle(
  String date, {
  required String today,
  required String locale,
  required String todayLabel,
  DateFormat? format,
}) => [
  if (date == today) todayLabel,
  (format ?? DateFormat.MMMEd(locale)).format(DateTime.parse(date)),
  ?holidayName(date),
].join(' · ');

/// 목록 뷰 — 오늘부터 30일 안의 일정을 날짜별로.
class _Agenda extends StatelessWidget {
  const _Agenda({required this.events});

  final List<Map<String, dynamic>> events;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final days = agenda(events, from: DateTime.now());
    if (days.isEmpty) {
      return Center(
        child: Text(
          keepAll(l.agendaEmpty),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final today = ymd(DateTime.now());
    final dayFormat = DateFormat.MMMEd(locale);
    return ListView(
      padding: EdgeInsets.only(bottom: listBottomPadding(context)),
      children: [
        for (final d in days) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
            // 공휴일은 빨간 글자에 이름을 붙인다 — 색만으로 알리지 않는다.
            child: Text(
              agendaDayTitle(
                d.date,
                today: today,
                locale: locale,
                todayLabel: l.calTodayLabel,
                format: dayFormat,
              ),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: holidayName(d.date) != null
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
            ),
          ),
          for (final e in d.events) _eventRow(e),
        ],
      ],
    );
  }
}

/// 목록 한 줄 — 앱 일정은 밀기·길게 누르기·메뉴가 있는 행, 기기 캘린더 일정은 읽기 전용 행.
Widget _eventRow(Map<String, dynamic> e) => isDeviceEvent(e)
    ? DeviceEventTile(key: ValueKey(e['id']), event: e)
    : _SwipeRow(key: ValueKey(e['id']), event: e);

/// 수정 시트를 띄우고, 시트 안의 '삭제'를 골랐으면 확인·되돌리기 흐름으로 잇는다.
Future<void> editEventWithDelete(
  BuildContext context,
  Map<String, dynamic> event,
) async {
  final result = await EventFormSheet.show(context, event: event);
  if (result == EventFormResult.delete && context.mounted) {
    await deleteEventWithUndo(context, event);
  }
}

/// 목록 행을 옆으로 밀기 — 왼쪽으로 밀면 확인 없이 지우고(되돌리기), 오른쪽으로 밀면
/// 내일로 옮긴다(행은 제자리로 돌아오고 목록이 새로 그려지며 내일 자리로 간다).
/// 지운 행은 목록이 다시 읽히기 전에 걷어야 하므로(지워진 Dismissible 이 트리에 남으면
/// 안 된다) 스스로 빈 칸이 된다.
class _SwipeRow extends StatefulWidget {
  const _SwipeRow({super.key, required this.event});

  final Map<String, dynamic> event;

  @override
  State<_SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<_SwipeRow> {
  bool _gone = false;

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Dismissible(
        key: ValueKey('event-swipe-${widget.event['id']}'),
        background: _SwipeBackground(
          alignment: Alignment.centerLeft,
          color: scheme.tertiaryContainer,
          foreground: scheme.onTertiaryContainer,
          icon: Icons.arrow_forward,
          label: l.fixToTomorrow,
        ),
        secondaryBackground: _SwipeBackground(
          alignment: Alignment.centerRight,
          color: scheme.errorContainer,
          foreground: scheme.onErrorContainer,
          icon: Icons.delete_outline,
          label: l.commonDelete,
        ),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.startToEnd) {
            await moveEventWithUndo(
              context,
              widget.event,
              date: shiftYmd(widget.event['date'] as String, 1),
              message: l.calMovedTomorrow,
            );
            return false;
          }
          return true;
        },
        onDismissed: (_) {
          setState(() => _gone = true);
          deleteEventWithUndo(context, widget.event, confirm: false);
        },
        child: _EventTile(event: widget.event, margin: EdgeInsets.zero),
      ),
    );
  }
}

/// 밀어낸 자리에 드러나는 색 띠 — 아이콘과 이름으로 어느 쪽이 무엇인지 알린다.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.alignment,
    required this.color,
    required this.foreground,
    required this.icon,
    required this.label,
  });

  final Alignment alignment;
  final Color color;
  final Color foreground;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// 행의 ⋮ 버튼 메뉴 항목(수정·삭제).
List<PopupMenuEntry<String>> _eventMenuItems(BuildContext context) {
  final l = AppLocalizations.of(context)!;
  final scheme = Theme.of(context).colorScheme;
  return [
    PopupMenuItem(
      value: 'edit',
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: _MenuRow(
        icon: Icons.edit_outlined,
        label: l.commonEdit,
        color: scheme.onSurface,
      ),
    ),
    PopupMenuItem(
      value: 'delete',
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: _MenuRow(
        icon: Icons.delete_outline,
        label: l.commonDelete,
        color: scheme.error,
      ),
    ),
  ];
}

/// 메뉴의 둥근 모서리 + 얇은 테두리(카드와 같은 결).
ShapeBorder _eventMenuShape(ColorScheme scheme) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(AppRadius.md),
  side: BorderSide(color: scheme.outlineVariant),
);

Future<void> _onEventMenu(
  BuildContext context,
  Map<String, dynamic> event,
  String? value,
) async {
  if (!context.mounted) return;
  final l = AppLocalizations.of(context)!;
  switch (value) {
    case 'delete':
      await deleteEventWithUndo(context, event);
    case 'edit':
      await editEventWithDelete(context, event);
    case 'copy_tomorrow':
      await duplicateEventWithUndo(
        context,
        event,
        days: 1,
        message: l.calCopiedTomorrow,
      );
    case 'copy_next_week':
      await duplicateEventWithUndo(
        context,
        event,
        days: 7,
        message: l.calCopiedNextWeek,
      );
  }
}

/// 일정을 길게 눌렀을 때의 시트(목록 행·주 뷰 블록·종일 칩이 같이 쓴다) — 수정, 내일·다음 주
/// 같은 시간에 하나 더, 삭제.
Future<void> _showEventSheet(
  BuildContext context,
  Map<String, dynamic> event,
) async {
  final l = AppLocalizations.of(context)!;
  final value = await showActionSheet(context, [
    SheetAction('edit', Icons.edit_outlined, l.commonEdit),
    SheetAction(
      'copy_tomorrow',
      Icons.control_point_duplicate_outlined,
      l.calCopyTomorrow,
    ),
    SheetAction('copy_next_week', Icons.next_week_outlined, l.calCopyNextWeek),
    SheetAction(
      'delete',
      Icons.delete_outline,
      l.commonDelete,
      destructive: true,
    ),
  ]);
  if (context.mounted) await _onEventMenu(context, event, value);
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  final Map<String, dynamic> event;

  /// 밀기 띠 안에 둘 때는 바깥 여백을 띠가 맡는다.
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final time = event['time'] as String?;
    final endTime = event['end_time'] as String?;
    final repeat = event['repeat'] as String?;
    final hasRepeat = repeat != null && repeat != 'none';
    final hasAlarm = event['alarm_yn'] == 1;
    return Card(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      // 행 전체를 탭하면 수정 시트 — 메뉴를 열지 않아도 바로 고칠 수 있다. 길게 누르면
      // ⋮ 와 같은 수정·삭제 시트.
      child: InkWell(
        onTap: () => editEventWithDelete(context, event),
        onLongPress: () => _showEventSheet(context, event),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // 좌측 고정폭 시간 컬럼(시간 없으면 '종일') — 세로 정렬로 스캔 속도 확보.
              // 글자를 키우면 '10:00' 이 '10:'/'00' 으로 갈라지지 않게 폭도 같이 키운다.
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(48),
                child: Text(
                  // 끝 시각이 있으면 두 줄('10:00' / '~12:00').
                  time == null
                      ? l.calAllDay
                      : endTime == null
                      ? time
                      : '$time\n~$endTime',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: time != null
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // 이벤트 컬러 액센트 바(구글 캘린더 리스트 관례) — 분류가 있으면 그 색.
              Consumer(
                builder: (context, ref, _) {
                  final c = categoryOf(
                    event,
                    ref.watch(eventCategoriesProvider),
                  );
                  return Tooltip(
                    message: c == null
                        ? ''
                        : c.label(AppLocalizations.of(context)!),
                    excludeFromSemantics: c == null,
                    child: Container(
                      key: ValueKey('event-bar-${event['id']}'),
                      width: 4,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c?.color ?? scheme.primary,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        event['title'] as String? ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (hasRepeat) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.repeat,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                    // 저장만 되고 안 보이던 alarm_yn 을 아이콘으로 노출.
                    if (hasAlarm) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.notifications_none,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: l.calEventMenu,
                position: PopupMenuPosition.under,
                // 항목 위아래의 빈 띠(ListTile 이 메뉴 항목 안에서 또 여백을 잡던 것)를
                // 없애고, 메뉴 자체는 둥근 모서리 + 얇은 테두리로 카드와 같은 결.
                // 메뉴 위아래 띠는 menuPadding 이다 — 0 으로 두고, 강조 배경이
                // 둥근 모서리를 따라 잘리도록 클립한다.
                menuPadding: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                shape: _eventMenuShape(scheme),
                color: scheme.surfaceContainerLow,
                onSelected: (value) => _onEventMenu(context, event, value),
                itemBuilder: _eventMenuItems,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 팝업 메뉴 한 줄 — 아이콘·문구를 같은 색으로, 여백 없이.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// 주·3일 시간표 머리의 '지난주 가져오기' 버튼 — 아이콘에 짧은 글자를 붙인다. 머리줄의
/// 날짜 범위가 밀려나지 않게 좁은 폭·큰 글자에서는 글자를 줄여 넣는다.
class _WeekCopyButton extends StatelessWidget {
  const _WeekCopyButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // 좁은 휴대폰(360 아래)에서는 버튼 폭을 줄인다. 글자는 1.3배까지만 키운다(머리 높이 고정).
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Tooltip(
        message: l.calWeekCopy,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: l.calWeekCopy,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: narrow ? 104 : 132),
            child: TextButton.icon(
              key: const Key('week-copy'),
              onPressed: onPressed,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(Icons.content_copy_rounded, size: 16),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  l.calWeekCopyShort,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

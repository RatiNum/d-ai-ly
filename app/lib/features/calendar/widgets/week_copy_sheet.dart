import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../data/week_copy.dart';

/// 지난주 일정 가져오기 시트 — 보이는 날들의 7일 전 일정을 고른다(기본 전부 선택). 넣을
/// 날에 이미 있는 일정은 흐리게 두어 고를 수 없다. 시트는 고른 행만 돌려주고, 넣기와
/// 스낵바는 [show] 가 한다.
class WeekCopySheet extends StatefulWidget {
  const WeekCopySheet({super.key, required this.items, required this.days});

  final List<WeekCopyItem> items;

  /// 보이는 날들(넣을 날들).
  final List<DateTime> days;

  /// [events](앱 일정)에서 [days] 의 지난주 일정을 골라 넣고 '일정 4개를 가져왔어요' +
  /// 되돌리기(넣은 것을 모두 지운다). 가져올 것이 없거나 다 있으면 시트 없이 알린다.
  static Future<void> show(
    BuildContext context, {
    required List<DateTime> days,
    required List<Map<String, dynamic>> events,
  }) async {
    // 시트가 닫힌 뒤에 쓸 것들은 미리 잡아 둔다.
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final items = weekCopyItems(events, days: days);
    if (items.isEmpty || items.every((i) => i.exists)) {
      showAppSnack(
        messenger,
        items.isEmpty ? l.calWeekCopyNone : l.calWeekCopyAllThere,
        replace: true,
      );
      return;
    }
    final picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WeekCopySheet(items: items, days: days),
    );
    if (picked == null || picked.isEmpty) return;
    final repo = container.read(calendarRepositoryProvider);
    try {
      final ids = await copyEventsForward(repo, picked);
      invalidateCalendarRelatedIn(container);
      if (ids.isEmpty) {
        showAppSnack(messenger, l.calWeekCopyAllThere, replace: true);
        return;
      }
      showAppSnack(
        messenger,
        l.calWeekCopyDone(ids.length),
        replace: true,
        actionLabel: l.commonUndo,
        onAction: () async {
          try {
            await deleteCopiedEvents(repo, ids);
            invalidateCalendarRelatedIn(container);
            showAppSnack(messenger, l.calWeekCopyUndone, replace: true);
          } catch (e) {
            debugPrint('week copy undo error: $e');
            showAppSnack(
              messenger,
              l.errorMsg,
              tone: SnackTone.error,
              replace: true,
            );
          }
        },
      );
    } catch (e) {
      debugPrint('week copy failed: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  @override
  State<WeekCopySheet> createState() => _WeekCopySheetState();
}

class _WeekCopySheetState extends State<WeekCopySheet> {
  late final List<bool> _picked = [for (final i in widget.items) !i.exists];

  /// 고를 수 있는 줄이 모두 골라져 있다.
  bool get _allPicked => [
    for (var i = 0; i < _picked.length; i++)
      if (!widget.items[i].exists) _picked[i],
  ].every((p) => p);

  void _toggleAll() {
    final pick = !_allPicked;
    setState(() {
      for (var i = 0; i < _picked.length; i++) {
        if (!widget.items[i].exists) _picked[i] = pick;
      }
    });
  }

  /// '10월 13일 – 10월 19일'.
  static String _range(DateFormat md, DateTime first, DateTime last) =>
      '${md.format(first)} – ${md.format(last)}';

  /// '화 · 19:00~20:00' — 요일은 지난주와 같다.
  static String _when(AppLocalizations l, WeekCopyItem item) {
    final day = l.weekdayShort('${DateTime.parse(item.date).weekday}');
    final time = item.event['time'] as String?;
    final end = item.event['end_time'] as String?;
    final at = time == null || time.isEmpty
        ? l.calAllDay
        : end == null || end.isEmpty
        ? time
        : '$time~$end';
    return '$day · $at';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final md = DateFormat.MMMd(Localizations.localeOf(context).toString());
    final count = _picked.where((p) => p).length;
    DateTime back(DateTime d) =>
        DateTime(d.year, d.month, d.day - weekCopyDays);
    final first = widget.days.first, last = widget.days.last;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 좁은 폭·큰 글자에서는 버튼이 제목 아래 줄로 내려간다.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    keepAll(l.calWeekCopy),
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed: _toggleAll,
                    child: Text(
                      _allPicked
                          ? l.calWeekCopySelectNone
                          : l.calWeekCopySelectAll,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                keepAll(
                  l.calWeekCopyHint(
                    _range(md, back(first), back(last)),
                    _range(md, first, last),
                  ),
                ),
                style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.items.length,
                itemBuilder: (_, i) {
                  final item = widget.items[i];
                  return CheckboxListTile(
                    value: _picked[i],
                    // 이미 있는 일정은 넣지 않는다 — 흐리게, 누를 수 없게.
                    onChanged: item.exists
                        ? null
                        : (v) => setState(() => _picked[i] = v ?? false),
                    title: Text(item.event['title'] as String? ?? ''),
                    subtitle: Text(
                      [
                        _when(l, item),
                        if (item.exists) l.calWeekCopyExists,
                      ].join(' · '),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: count == 0
                    ? null
                    : () => Navigator.of(context).pop([
                        for (var i = 0; i < _picked.length; i++)
                          if (_picked[i]) widget.items[i].event,
                      ]),
                child: Text(l.calWeekCopySave(count)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

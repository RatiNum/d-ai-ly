import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/schedule_photo.dart';

/// 사진에서 찾은 일정 — 저장할 것을 고른다(기본 전부 선택).
///
/// OCR·해석은 틀릴 수 있으므로 바로 저장하지 않고 한 번 보여 준다(제안서 FR-20
/// '미리보기 후 선택 저장'). 시트는 고른 번호만 돌려주고, 저장은 호출부가 한다.
class SchedulePreviewSheet extends StatefulWidget {
  const SchedulePreviewSheet({super.key, required this.plan});

  final SchedulePhotoPlan plan;

  static Future<List<int>?> show(
    BuildContext context,
    SchedulePhotoPlan plan,
  ) => showModalBottomSheet<List<int>>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SchedulePreviewSheet(plan: plan),
  );

  @override
  State<SchedulePreviewSheet> createState() => _SchedulePreviewSheetState();
}

class _SchedulePreviewSheetState extends State<SchedulePreviewSheet> {
  late final List<bool> _picked = List.filled(widget.plan.items.length, true);

  String _when(AppLocalizations l, SchedulePreviewItem e) {
    final day = e.weekday != null
        ? l.weekdayShort('${e.weekday}')
        : (e.date ?? '')
              .replaceFirst(RegExp(r'^\d{4}-'), '')
              .replaceAll('-', '/');
    final time = e.start == null
        ? l.calAllDay
        : e.end == null
        ? e.start!
        : '${e.start}~${e.end}';
    return '$day $time';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final grid = widget.plan.source == SchedulePhotoSource.grid;
    final count = _picked.where((p) => p).length;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                grid ? l.photoScheduleTitle : l.photoScheduleTitleEvents,
                style: text.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                keepAll(grid ? l.photoScheduleHint : l.photoScheduleHintEvents),
                style: text.bodySmall,
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.plan.items.length,
                itemBuilder: (_, i) {
                  final e = widget.plan.items[i];
                  return CheckboxListTile(
                    value: _picked[i],
                    onChanged: (v) => setState(() => _picked[i] = v ?? false),
                    title: Text(e.title),
                    subtitle: Text(
                      [
                        _when(l, e),
                        if (e.detail != null) e.detail!,
                      ].join(' · '),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                },
              ),
            ),
            if (widget.plan.untimed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text(
                  keepAll(
                    l.photoScheduleUntimed(widget.plan.untimed.join(', ')),
                  ),
                  style: text.bodySmall,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: count == 0
                    ? null
                    : () => Navigator.of(context).pop([
                        for (var i = 0; i < _picked.length; i++)
                          if (_picked[i]) i,
                      ]),
                child: Text(l.photoScheduleSave(count)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

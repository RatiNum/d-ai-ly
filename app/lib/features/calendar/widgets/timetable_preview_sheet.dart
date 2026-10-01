import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../data/timetable_grid.dart';

/// 시간표 사진에서 읽은 수업 목록 — 저장할 것을 고른다(기본 전부 선택).
///
/// OCR·격자 해석은 틀릴 수 있으므로 바로 저장하지 않고 한 번 보여 준다(제안서 FR-20
/// '미리보기 후 선택 저장'). 시트는 고른 항목만 돌려주고, 저장은 호출부가 디스패처로 한다.
class TimetablePreviewSheet extends StatefulWidget {
  const TimetablePreviewSheet({super.key, required this.entries});

  final List<TimetableEntry> entries;

  static Future<List<TimetableEntry>?> show(
    BuildContext context,
    List<TimetableEntry> entries,
  ) => showModalBottomSheet<List<TimetableEntry>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => TimetablePreviewSheet(entries: entries),
  );

  @override
  State<TimetablePreviewSheet> createState() => _TimetablePreviewSheetState();
}

class _TimetablePreviewSheetState extends State<TimetablePreviewSheet> {
  late final List<bool> _picked = List.filled(widget.entries.length, true);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final count = _picked.where((p) => p).length;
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
                l.photoScheduleTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                l.photoScheduleHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.entries.length,
                itemBuilder: (_, i) {
                  final e = widget.entries[i];
                  return CheckboxListTile(
                    value: _picked[i],
                    onChanged: (v) => setState(() => _picked[i] = v ?? false),
                    title: Text(e.title),
                    subtitle: Text(
                      [
                        '${l.weekdayShort('${e.weekday}')} ${e.start}',
                        if (e.detail != null) e.detail!,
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
                        for (var i = 0; i < widget.entries.length; i++)
                          if (_picked[i]) widget.entries[i],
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

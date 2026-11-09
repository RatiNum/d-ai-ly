import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/function_dispatcher.dart' show TargetQuestion;
import '../data/input_result_summary.dart' show describeRecordChoice;

/// 고치거나 지울 기록이 여럿일 때 하나를 고르는 시트 — '회의 4시로 옮겨줘'에 내일 회의가
/// 둘이면 둘을 보여 준다. 줄을 누르면 고른 순번, 취소·밖을 누르면 null(아무것도 바꾸지
/// 않는다). 누르기만으로 쓰고(마우스 올리기·오른쪽 클릭 없음), 글자를 키워도 줄이 접혀
/// 다 보이게 목록은 스크롤된다.
Future<int?> showTargetChoiceSheet(
  BuildContext context,
  TargetQuestion question, {
  DateTime? now,
}) {
  final l = AppLocalizations.of(context)!;
  final korean = Localizations.localeOf(context).languageCode == 'ko';
  final what = switch (question.kind) {
    'expense' => l.editKindExpense,
    'income' => l.editKindIncome,
    'alarm' => l.editKindAlarm,
    _ => l.editKindEvent,
  };
  final icon = switch (question.kind) {
    'expense' || 'income' => Icons.receipt_long_outlined,
    'alarm' => Icons.alarm_outlined,
    _ => Icons.event_outlined,
  };
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.8;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                keepAll(
                  question.delete
                      ? l.deleteChooseTitle(what)
                      : l.editChooseTitle(what),
                ),
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (var i = 0; i < question.choices.length; i++)
              ListTile(
                key: ValueKey('target-choice-$i'),
                leading: Icon(icon, color: scheme.primary),
                title: Text(
                  keepAll(
                    describeRecordChoice(
                      question.choices[i],
                      l,
                      korean: korean,
                      now: now,
                    ),
                  ),
                ),
                onTap: () => Navigator.pop(sheetContext, i),
              ),
            const Divider(height: 1),
            ListTile(
              key: const ValueKey('target-choice-cancel'),
              leading: const Icon(Icons.close),
              title: Text(l.commonCancel),
              onTap: () => Navigator.pop(sheetContext),
            ),
          ],
        ),
      );
    },
  );
}

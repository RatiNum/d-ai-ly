import 'package:flutter/material.dart';

import '../../shared/quick/quick_kind_bar.dart';
import '../alarms/widgets/quick_alarm_sheet.dart';
import '../calendar/widgets/quick_event_sheet.dart';
import '../expenses/data/quick_money_catalog.dart';
import '../expenses/widgets/quick_money_sheet.dart';
import '../goals/widgets/goal_quick_sheet.dart';

/// 종류마다 간편 입력 시트를 여는 길. 시트가 다른 종류로 옮기면 [QuickSwitch] 를 돌려준다.
/// 새 시트를 더하면 여기와 [quickEntryKinds] 에 한 줄씩 더한다.
Future<QuickSwitch?> _open(BuildContext context, QuickEntryKind kind) =>
    switch (kind) {
      QuickEntryKind.expense => QuickMoneySheet.show(context),
      QuickEntryKind.income => QuickMoneySheet.show(
        context,
        kind: QuickMoneyKind.income,
      ),
      QuickEntryKind.event => QuickEventSheet.show(context),
      QuickEntryKind.alarm => QuickAlarmSheet.show(context),
      QuickEntryKind.goal => GoalQuickSheet.show(context),
    };

/// 간편 입력을 연다 — 시트 맨 위 칩 줄로 다른 종류를 고르면 그 시트를 이어서 연다.
/// [initialCategory] 는 처음 여는 가계부 시트를 그 분류의 금액 단계로 연다(홈 위젯 버튼).
Future<void> openQuickEntry(
  BuildContext context,
  QuickEntryKind kind, {
  String? initialCategory,
}) async {
  var next = kind;
  var first = true;
  // 칩을 잇달아 눌러도 시트는 한 번에 하나다. 오가는 횟수에 끝을 둔다(실수로 맴돌지 않게).
  for (var i = 0; i < 20 && context.mounted; i++) {
    final QuickSwitch? switched;
    if (first &&
        initialCategory != null &&
        (next == QuickEntryKind.expense || next == QuickEntryKind.income)) {
      switched = await QuickMoneySheet.show(
        context,
        kind: next == QuickEntryKind.income
            ? QuickMoneyKind.income
            : QuickMoneyKind.expense,
        initialCategory: initialCategory,
      );
    } else {
      switched = await _open(context, next);
    }
    first = false;
    if (switched == null) return;
    next = switched.kind;
  }
}

/// 입력바의 간편 입력 버튼이 처음 여는 종류 — 지금 보고 있는 탭에 맞춘다. 캘린더 탭은
/// 일정, 목표 탭은 목표(시트가 있으면), 그 밖은 지출.
QuickEntryKind quickKindForTab(String tab) => switch (tab) {
  'calendar' => QuickEntryKind.event,
  'goals' when quickEntryKinds.contains(QuickEntryKind.goal) =>
    QuickEntryKind.goal,
  _ => QuickEntryKind.expense,
};

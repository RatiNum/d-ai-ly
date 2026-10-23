import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// 간편 입력의 종류 — 시트 맨 위 칩 줄([QuickKindBar])로 서로 옮겨 다닌다.
enum QuickEntryKind { expense, income, event, alarm, goal }

/// 칩 줄에 보이는 종류(간편 입력 시트가 있는 것만, 이 순서로). 시트가 생기면 여기와
/// features/quick/quick_entry.dart 의 여는 길에 한 줄씩 더한다.
const quickEntryKinds = [
  QuickEntryKind.expense,
  QuickEntryKind.income,
  QuickEntryKind.event,
  QuickEntryKind.alarm,
  QuickEntryKind.goal,
];

/// 시트가 다른 종류로 옮기겠다며 돌려주는 값 — 여는 쪽(openQuickEntry)이 이어서 연다.
@immutable
class QuickSwitch {
  const QuickSwitch(this.kind);

  final QuickEntryKind kind;
}

String quickKindLabel(AppLocalizations l, QuickEntryKind kind) =>
    switch (kind) {
      QuickEntryKind.expense => l.kindExpense,
      QuickEntryKind.income => l.kindIncome,
      QuickEntryKind.event => l.kindEvent,
      QuickEntryKind.alarm => l.kindAlarm,
      QuickEntryKind.goal => l.kindGoal,
    };

/// 간편 입력 시트 맨 위의 종류 칩 줄 — 지출 · 수입 · 일정 …. 고른 종류가 [current] 다.
///
/// 시트 안에서 바꿀 수 있는 종류(가계부 시트의 지출↔수입)는 [onSelected] 가 처리하고
/// true 를 돌려준다. 아니면 시트를 닫으며 [QuickSwitch] 를 돌려줘, 여는 쪽이 그 종류의
/// 시트를 이어서 연다. 칩은 글자만 두어 휴대폰 폭에서 한 줄에 다 보이고, 좁은 폭·큰
/// 글자에서는 다음 줄로 내려간다(가로로 밀어 숨기지 않는다).
class QuickKindBar extends StatelessWidget {
  const QuickKindBar({super.key, required this.current, this.onSelected});

  final QuickEntryKind current;

  /// 시트 안에서 처리했으면 true. null 이거나 false 면 시트를 닫고 옮긴다.
  final bool Function(QuickEntryKind kind)? onSelected;

  void _select(BuildContext context, QuickEntryKind kind) {
    if (kind == current) return;
    if (onSelected?.call(kind) ?? false) return;
    Navigator.of(context).pop(QuickSwitch(kind));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Semantics(
      label: l.quickKindBarLabel,
      container: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final kind in quickEntryKinds)
            ChoiceChip(
              label: Text(quickKindLabel(l, kind)),
              selected: kind == current,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => _select(context, kind),
            ),
        ],
      ),
    );
  }
}

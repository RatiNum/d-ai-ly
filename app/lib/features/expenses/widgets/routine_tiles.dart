import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../input/data/applied_record.dart';
import '../../input/data/input_result_summary.dart' show undoneMessage;
import '../../input/data/input_undo.dart';
import '../../suggestions/data/favorites.dart' show josaEulReul;
import '../../usability/data/usability_probe.dart';
import '../data/quick_money_catalog.dart';
import '../data/routines.dart';

/// 묶음 provider 들을 다시 읽게 한다(두기·풀기·이름 바꾸기 뒤). 되돌리기는 타일이 사라진
/// 뒤에 돌 수 있어 위젯 ref 대신 컨테이너로 무효화한다.
void refreshRoutinesIn(ProviderContainer container) {
  container.invalidate(routinesProvider);
  container.invalidate(routineOfferProvider);
}

/// 묶음의 지출을 오늘 날짜로 한 번에 적고 '아침 묶음 2건을 기록했어요' + 되돌리기(모두
/// 지운다)를 띄운다.
Future<void> recordRoutineWithUndo(
  BuildContext context,
  Routine routine,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final today = container.read(currentDayProvider);
  final List<AppliedRecord> records;
  try {
    records = await recordRoutine(
      container.read(expensesRepositoryProvider),
      routine,
      today: today,
    );
  } catch (e) {
    debugPrint('routine record failed: $e');
    invalidateMoneyRelatedIn(container, month: ym(today), income: false);
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    return;
  }
  invalidateMoneyRelatedIn(container, month: ym(today), income: false);
  UsabilityProbe.saved(UsabilityMethod.tile, records.map((r) => r.kind));
  final undo = canUndoAll(records);
  showAppSnack(
    messenger,
    l.routineRecorded(routine.displayName(l), records.length),
    replace: true,
    actionLabel: undo ? l.commonUndo : null,
    onAction: undo
        ? () async {
            try {
              await undoApplied(container, records);
              showAppSnack(messenger, undoneMessage(l, records), replace: true);
            } catch (e) {
              debugPrint('routine undo error: $e');
              showAppSnack(
                messenger,
                l.errorMsg,
                tone: SnackTone.error,
                replace: true,
              );
            }
          }
        : null,
  );
}

/// 제안 [두기] — 묶음으로 두고(타일 줄 맨 앞) 알린다. 되돌리면 묶음을 빼고 다시 묻는다.
Future<void> keepRoutineCandidate(
  BuildContext context,
  RoutineCandidate candidate,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final store = container.read(routinesLearningProvider).store;
  final routine = Routine(
    id: newRoutineId(),
    slot: candidate.slot,
    items: candidate.items,
  );
  try {
    await store.insert(routine);
  } catch (e) {
    debugPrint('routine keep failed: $e');
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    return;
  }
  refreshRoutinesIn(container);
  final name = routine.displayName(l);
  showAppSnack(
    messenger,
    l.routineCreated(name, josaEulReul(name)),
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await store.remove(routine.id);
      refreshRoutinesIn(container);
    },
  );
}

/// 제안 [아니요] — 이 묶음은 다시 묻지 않는다.
Future<void> declineRoutineCandidate(
  BuildContext context,
  RoutineCandidate candidate,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await container
        .read(routinesLearningProvider)
        .store
        .dismiss(candidate.setKey);
  } catch (e) {
    debugPrint('routine decline failed: $e');
    return;
  }
  container.invalidate(routineOfferProvider);
  showAppSnack(messenger, l.routineDeclined, replace: true);
}

/// 이름 바꾸기 — 비우거나 자동 이름 그대로면 때로 지은 이름으로 둔다(언어를 따라 바뀐다).
Future<void> renameRoutine(BuildContext context, Routine routine) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final auto = l.routineAutoName(routine.slot.name);
  final name = await showDialog<String>(
    context: context,
    useRootNavigator: false,
    builder: (_) => _RenameDialog(initial: routine.displayName(l)),
  );
  if (name == null) return;
  try {
    await container
        .read(routinesLearningProvider)
        .store
        .rename(routine.id, name == auto ? null : name);
    container.invalidate(routinesProvider);
  } catch (e) {
    debugPrint('routine rename failed: $e');
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
  }
}

/// 묶음 풀기 — 묶음만 빼고(적은 기록은 그대로) 같은 묶음은 다시 묻지 않는다. 되돌리면
/// 같은 자리에 다시 둔다.
Future<void> unbundleRoutine(BuildContext context, Routine routine) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final store = container.read(routinesLearningProvider).store;
  final int index;
  try {
    index = await store.remove(routine.id);
    if (index < 0) return;
    await store.dismiss(routine.setKey);
  } catch (e) {
    debugPrint('routine unbundle failed: $e');
    showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    return;
  }
  refreshRoutinesIn(container);
  final name = routine.displayName(l);
  showAppSnack(
    messenger,
    l.routineUnbundled(name, josaEulReul(name)),
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await store.insert(routine, index: index);
      refreshRoutinesIn(container);
    },
  );
}

/// 이름 입력 — 컨트롤러를 대화상자가 가진다(닫히는 동안에도 칸이 그려진다).
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  // 휴대폰에서 바로 새 이름을 칠 수 있게 처음 이름을 모두 골라 둔다.
  late final _ctrl = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _ctrl.text.trim());

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.routineRename),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLength: 20,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: l.routineNameLabel),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(onPressed: _done, child: Text(l.commonSave)),
      ],
    );
  }
}

/// 묶음 타일 — 겹친 분류 그림 + 이름 + '5,950원 · 2건'. 탭=오늘 날짜로 한 번에 기록
/// (되돌리기 하나로 모두 지운다), 길게 누르기=이름 바꾸기 · 묶음 풀기. 자주 쓰는 기록
/// 타일과 같은 크기다.
class RoutineTile extends StatefulWidget {
  const RoutineTile({super.key, required this.routine});

  final Routine routine;

  @override
  State<RoutineTile> createState() => _RoutineTileState();
}

enum _RoutineMenu { rename, unbundle }

class _RoutineTileState extends State<RoutineTile> {
  /// 적는 중에는 다시 누른 것을 버린다(연타로 묶음이 두 번 적히지 않게).
  bool _busy = false;

  Future<void> _record() async {
    if (_busy) return;
    _busy = true;
    try {
      await recordRoutineWithUndo(context, widget.routine);
    } finally {
      _busy = false;
    }
  }

  Future<void> _menu() async {
    final l = AppLocalizations.of(context)!;
    final choice = await showActionSheet(context, [
      SheetAction(_RoutineMenu.rename, Icons.edit_outlined, l.routineRename),
      SheetAction(
        _RoutineMenu.unbundle,
        Icons.layers_clear_outlined,
        l.routineUnbundle,
      ),
    ]);
    if (!mounted) return;
    switch (choice) {
      case _RoutineMenu.rename:
        await renameRoutine(context, widget.routine);
      case _RoutineMenu.unbundle:
        await unbundleRoutine(context, widget.routine);
      case null:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final r = widget.routine;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tt = theme.textTheme;
    final money = MoneyColors.of(context);
    // 자주 쓰는 기록 타일과 같은 색 — 겹친 그림의 테두리가 바탕과 같은 색이어야 해서
    // 화면 바탕 위에 미리 섞어 둔다.
    final tile = Color.alphaBlend(
      scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      theme.scaffoldBackgroundColor,
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        onLongPressHint: l.routineMenuHint,
        child: Material(
          color: tile,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: _record,
            onLongPress: _menu,
            child: SizedBox(
              width: 120,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StackedIcons(
                      icons: [
                        for (final i in r.items.take(3))
                          quickIconForName(
                                i.category,
                                kind: QuickMoneyKind.expense,
                              ) ??
                              Icons.receipt_long,
                      ],
                      bg: money.expenseBg,
                      fg: money.expenseFg,
                      ring: tile,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      r.displayName(l),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.size(
                        tt.bodySmall,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    // 큰 글자에서는 줄여 넣는다(타일 폭은 고정).
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        l.routineTileSummary(
                          l.amountWon(r.total),
                          r.items.length,
                        ),
                        style: AppType.size(tt.labelLarge).copyWith(
                          fontWeight: FontWeight.w700,
                          color: money.expenseFg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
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
}

/// 묶음에 든 지출의 분류 그림을 옆으로 겹쳐 쌓은 것(앞의 셋까지, 첫 그림이 맨 위).
class _StackedIcons extends StatelessWidget {
  const _StackedIcons({
    required this.icons,
    required this.bg,
    required this.fg,
    required this.ring,
  });

  final List<IconData> icons;
  final Color bg;
  final Color fg;

  /// 겹친 자리를 가르는 테두리 — 타일 바탕색.
  final Color ring;

  static const _size = 32.0;

  /// 뒤 그림이 거의 다 보이게 조금만 겹친다(셋이면 76 — 타일 안쪽 폭 100 안).
  static const _step = 22.0;

  @override
  Widget build(BuildContext context) {
    final n = icons.length;
    return SizedBox(
      width: _size + _step * (n - 1),
      height: _size,
      child: Stack(
        children: [
          for (var i = n - 1; i >= 0; i--)
            Positioned(
              left: _step * i,
              child: Container(
                width: _size,
                height: _size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bg,
                  border: Border.all(color: ring, width: 2),
                ),
                child: Icon(icons[i], size: 16, color: fg),
              ),
            ),
        ],
      ),
    );
  }
}

/// '자주 쓰는 기록' 안의 묶음 제안 — '아침마다 지하철 1,450원과 스타벅스 4,500원을 같이
/// 적으시네요. 한 번에 적는 묶음으로 둘까요?' [아니요] [두기]. 한 번에 하나만.
class RoutineOfferStrip extends StatefulWidget {
  const RoutineOfferStrip({super.key, required this.candidate});

  final RoutineCandidate candidate;

  @override
  State<RoutineOfferStrip> createState() => _RoutineOfferStripState();
}

class _RoutineOfferStripState extends State<RoutineOfferStrip> {
  /// 답하는 중에는 버튼을 막는다(연타로 묶음이 두 번 생기지 않게).
  bool _busy = false;

  Future<void> _run(
    Future<void> Function(BuildContext, RoutineCandidate) answer,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    await answer(context, widget.candidate);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final c = widget.candidate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.layers_outlined,
                      size: 20,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      keepAll(
                        l.routineOffer(
                          c.slot.name,
                          routineItemsPhrase(l, c.items),
                        ),
                      ),
                      style: AppType.size(
                        tt.bodyMedium,
                      ).copyWith(color: scheme.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(declineRoutineCandidate),
                    child: Text(l.routineOfferNo),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy ? null : () => _run(keepRoutineCandidate),
                    child: Text(l.routineOfferKeep),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

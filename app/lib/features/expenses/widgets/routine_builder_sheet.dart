import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/money_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../suggestions/data/favorites.dart' show josaEulReul;
import '../data/frequent_money.dart';
import '../data/quick_money_catalog.dart';
import '../data/routines.dart';
import 'routine_tiles.dart' show refreshRoutinesIn;

/// '묶음 만들기' — 자주 쓰는 지출 가운데 2~5개를 골라 한 번에 적는 묶음으로 둔다. 자주
/// 쓰는 기록 타일을 길게 눌러 연다(누른 타일은 골라 둔 채로).
class RoutineBuilderSheet extends ConsumerStatefulWidget {
  const RoutineBuilderSheet({super.key, required this.combos, this.initial});

  /// 고를 수 있는 지출(자주 쓰는 기록 줄의 지출, 보이는 순서대로).
  final List<FrequentCombo> combos;
  final FrequentCombo? initial;

  /// 저장하면 시트를 닫고 '아침 묶음을 만들었어요'를 띄운다.
  static Future<void> show(
    BuildContext context, {
    required List<FrequentCombo> combos,
    FrequentCombo? initial,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context)!;
    final made = await showModalBottomSheet<Routine>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => RoutineBuilderSheet(combos: combos, initial: initial),
    );
    if (made == null) return;
    final name = made.displayName(l);
    showAppSnack(
      messenger,
      l.routineCreated(name, josaEulReul(name)),
      replace: true,
    );
  }

  @override
  ConsumerState<RoutineBuilderSheet> createState() =>
      _RoutineBuilderSheetState();
}

class _RoutineBuilderSheetState extends ConsumerState<RoutineBuilderSheet> {
  late final _picked = <String>{?widget.initial?.key};
  bool _saving = false;

  /// 저장하지 못했다 — 시트 안에 알린다(스낵바는 시트 뒤에 가린다).
  bool _failed = false;

  List<FrequentCombo> get _chosen => [
    for (final c in widget.combos)
      if (_picked.contains(c.key)) c,
  ];

  bool get _ready =>
      _picked.length >= RoutineRules.minItems &&
      _picked.length <= RoutineRules.maxItems;

  void _toggle(FrequentCombo c, bool on) => setState(() {
    _failed = false;
    if (on) {
      _picked.add(c.key);
    } else {
      _picked.remove(c.key);
    }
  });

  Future<void> _save() async {
    if (!_ready || _saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    final learning = ref.read(routinesLearningProvider);
    final items = [
      for (final c in _chosen)
        RoutineItem(category: c.category, merchant: c.note, amount: c.amount),
    ];
    try {
      final routine = Routine(
        id: newRoutineId(),
        slot: await learning.slotFor(items, now: DateTime.now()),
        items: items,
      );
      await learning.store.insert(routine);
      refreshRoutinesIn(container);
      if (mounted) Navigator.of(context).pop(routine);
    } catch (e) {
      debugPrint('routine make failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final money = MoneyColors.of(context);
    final chosen = _chosen;
    final full = _picked.length >= RoutineRules.maxItems;
    final total = chosen.fold(0, (s, c) => s + c.amount);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            keepAll(l.routineMake),
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          // 머리의 요약 — 둘을 고르기 전에는 고를 수를 알려 준다.
          Text(
            keepAll(
              chosen.length < RoutineRules.minItems
                  ? l.routineMakeHint
                  : l.routineTileSummary(l.amountWon(total), chosen.length),
            ),
            style: tt.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in widget.combos)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _picked.contains(c.key),
                    // 다섯을 고르면 나머지는 막는다(고른 것은 뺄 수 있다).
                    onChanged: _saving || (full && !_picked.contains(c.key))
                        ? null
                        : (v) => _toggle(c, v ?? false),
                    secondary: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: money.expenseBg,
                      ),
                      child: Icon(
                        quickIconForName(
                              c.category,
                              kind: QuickMoneyKind.expense,
                            ) ??
                            Icons.receipt_long,
                        size: 20,
                        color: money.expenseFg,
                      ),
                    ),
                    title: Text(keepAll(c.label(l))),
                    subtitle: Text(
                      keepAll(
                        c.note != null && c.category != null
                            ? '${c.category} · ${l.amountWon(c.amount)}'
                            : l.amountWon(c.amount),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_failed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                keepAll(l.errorMsg),
                style: tt.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _ready && !_saving ? _save : null,
            child: Text(l.commonSave),
          ),
        ],
      ),
    );
  }
}

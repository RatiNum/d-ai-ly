import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../data/frequent_money.dart';
import '../data/quick_money_catalog.dart';
import '../data/routines.dart';
import 'money_actions.dart';
import 'routine_builder_sheet.dart';
import 'routine_tiles.dart';

/// 가계부 내역 위 '자주 쓰는 기록' 타일 줄 — 둔 묶음(한 번에 여러 건)이 맨 앞, 그다음 최근
/// 두 달 동안 두 번 이상 적은 지출·수입. 같이 적는 지출이 보이면 묶음으로 둘지 묻는 띠가
/// 줄 위에 뜬다. 타일을 누르면 오늘 날짜로 기록하고(되돌리기), 길게 누르면 숨기거나 묶음을
/// 만든다. 비어 있으면 안 보인다.
class FrequentTiles extends ConsumerWidget {
  const FrequentTiles({super.key, this.kind});

  /// 내역 필터를 따라 이 종류만 보인다. null 이면 모두.
  final QuickMoneyKind? kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all =
        ref.watch(frequentMoneyProvider).asData?.value ??
        const <FrequentCombo>[];
    final combos = kind == null
        ? all
        : [
            for (final c in all)
              if (c.kind == kind) c,
          ];
    // 묶음은 지출만 담는다 — 수입만 볼 때는 묶음도 제안도 띄우지 않는다.
    final withRoutines = kind != QuickMoneyKind.income;
    final routines = withRoutines
        ? ref.watch(routinesProvider).asData?.value ?? const <Routine>[]
        : const <Routine>[];
    final offer = withRoutines
        ? ref.watch(routineOfferProvider).asData?.value
        : null;
    final bundleable =
        withRoutines &&
            (ref.watch(routinesEnabledProvider).asData?.value ?? false)
        ? [
            for (final c in all)
              if (!c.isIncome) c,
          ]
        : const <FrequentCombo>[];
    if (combos.isEmpty && routines.isEmpty && offer == null) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              l.frequentMoneyTitle,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (offer != null)
            RoutineOfferStrip(key: ValueKey(offer.setKey), candidate: offer),
          // 좁은 폭에서는 옆으로 넘겨 본다(세로로 쌓으면 내역이 밀려 내려간다).
          if (routines.isNotEmpty || combos.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final r in routines)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: RoutineTile(key: ValueKey(r.id), routine: r),
                    ),
                  for (final c in combos)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _FrequentTile(combo: c, bundleable: bundleable),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum _TileMenu { bundle, hide }

/// 타일 하나 — 분류 그림 + 이름(사용처·메모) + 금액. 탭=오늘 기록, 길게 누르기=묶음
/// 만들기(지출이 둘 이상일 때) · 숨기기.
class _FrequentTile extends StatelessWidget {
  const _FrequentTile({required this.combo, required this.bundleable});

  final FrequentCombo combo;

  /// '묶음 만들기'에서 고를 수 있는 지출. 함께 적는 기록을 꺼 두었으면 비어 있다.
  final List<FrequentCombo> bundleable;

  bool get _canBundle =>
      !combo.isIncome && bundleable.length >= RoutineRules.minItems;

  Future<void> _menu(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final container = ProviderScope.containerOf(context, listen: false);
    final choice = await showActionSheet(context, [
      if (_canBundle)
        SheetAction(_TileMenu.bundle, Icons.layers_outlined, l.routineMake),
      SheetAction(
        _TileMenu.hide,
        Icons.visibility_off_outlined,
        l.frequentMoneyHide,
      ),
    ]);
    switch (choice) {
      case _TileMenu.hide:
        await container.read(frequentMoneyLearningProvider).hide(combo);
        container.invalidate(frequentMoneyProvider);
      case _TileMenu.bundle:
        if (!context.mounted) return;
        await RoutineBuilderSheet.show(
          context,
          combos: bundleable,
          initial: combo,
        );
      case null:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = combo;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final money = MoneyColors.of(context);
    final (bg, fg) = c.isIncome
        ? (money.incomeBg, money.incomeFg)
        : (money.expenseBg, money.expenseFg);
    final icon =
        quickIconForName(c.category, kind: c.kind) ??
        (c.isIncome ? Icons.payments : Icons.receipt_long);
    final amount = '${c.isIncome ? '+' : '-'}${l.amountWon(c.amount)}';
    // 타일 하나가 '이름 금액' 버튼 하나로 읽힌다.
    return MergeSemantics(
      child: Semantics(
        button: true,
        onLongPressHint: _canBundle
            ? l.frequentMoneyMenuHint
            : l.frequentMoneyHide,
        child: Material(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => repeatMoneyTodayWithUndo(
              context,
              c.toRow(),
              isIncome: c.isIncome,
            ),
            onLongPress: () => _menu(context),
            child: SizedBox(
              width: 120,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bg,
                      ),
                      child: Icon(icon, size: 18, color: fg),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.label(l),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.size(
                        tt.bodySmall,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    // 큰 글자에서는 금액을 줄여 넣는다(타일 폭은 고정).
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        amount,
                        style: AppType.size(tt.labelLarge).copyWith(
                          fontWeight: FontWeight.w700,
                          color: fg,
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

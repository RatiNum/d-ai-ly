import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../data/frequent_money.dart';
import '../data/quick_money_catalog.dart';
import 'money_actions.dart';

/// 가계부 내역 위 '자주 쓰는 기록' 타일 줄 — 최근 두 달 동안 두 번 이상 적은 지출·수입.
/// 누르면 오늘 날짜로 하나 더 기록하고(되돌리기), 길게 누르면 숨긴다. 비어 있으면 안 보인다.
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
    if (combos.isEmpty) return const SizedBox.shrink();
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
          // 좁은 폭에서는 옆으로 넘겨 본다(세로로 쌓으면 내역이 밀려 내려간다).
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in combos)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FrequentTile(combo: c),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 타일 하나 — 분류 그림 + 이름(사용처·메모) + 금액. 탭=오늘 기록, 길게 누르기=숨기기.
class _FrequentTile extends ConsumerWidget {
  const _FrequentTile({required this.combo});

  final FrequentCombo combo;

  Future<void> _hide(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final container = ProviderScope.containerOf(context, listen: false);
    final hide = await showActionSheet(context, [
      SheetAction(true, Icons.visibility_off_outlined, l.frequentMoneyHide),
    ]);
    if (hide != true) return;
    await container.read(frequentMoneyLearningProvider).hide(combo);
    container.invalidate(frequentMoneyProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
        onLongPressHint: l.frequentMoneyHide,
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
            onLongPress: () => _hide(context),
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

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/quick_money_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../data/quick_money_catalog.dart';
import '../widgets/quick_money_sheet.dart' show quickCategoryLabel;

/// 분류 묶음의 보이는 이름.
String quickGroupLabel(AppLocalizations l, QuickGroup g) => switch (g) {
  QuickGroup.food => l.quickGroupFood,
  QuickGroup.transport => l.quickGroupTransport,
  QuickGroup.shopping => l.quickGroupShopping,
  QuickGroup.home => l.quickGroupHome,
  QuickGroup.health => l.quickGroupHealth,
  QuickGroup.leisure => l.quickGroupLeisure,
  QuickGroup.education => l.quickGroupEducation,
  QuickGroup.relations => l.quickGroupRelations,
  QuickGroup.work => l.quickGroupWork,
  QuickGroup.gifts => l.quickGroupGifts,
  QuickGroup.finance => l.quickGroupFinance,
  QuickGroup.other => l.otherCategory,
};

/// 분류 편집 — 간편 입력에 보일 분류와 순서를 고른다(지출·수입 따로).
///
/// 위는 보이는 분류(끌어서 순서 바꾸기·빼기), 아래는 전체 분류를 묶음별 칩으로 보여 준다.
/// 칩을 누르면 끝에 더하고, 이미 보이는 칩을 누르면 뺀다. 바꾸는 즉시 저장되고 열려 있는
/// 간편 입력에도 바로 보인다. 분류는 하나 이상 남는다. '첫 줄 자동 정렬' 스위치는 분류
/// 자동 정렬 학습(quick_order)을 켜고 끈다(지출·수입 공통).
class QuickCategoryEditor extends ConsumerStatefulWidget {
  const QuickCategoryEditor({
    super.key,
    this.initialKind = QuickMoneyKind.expense,
  });

  final QuickMoneyKind initialKind;

  static Future<void> open(
    BuildContext context, {
    QuickMoneyKind kind = QuickMoneyKind.expense,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => QuickCategoryEditor(initialKind: kind),
    ),
  );

  @override
  ConsumerState<QuickCategoryEditor> createState() =>
      _QuickCategoryEditorState();
}

class _QuickCategoryEditorState extends ConsumerState<QuickCategoryEditor> {
  late QuickMoneyKind _kind = widget.initialKind;

  QuickCategoriesController get _ctrl =>
      ref.read(quickCategoriesProvider(_kind).notifier);

  /// 첫 줄 자동 정렬 켜짐. 설정을 읽기 전에는 null.
  bool? _autoOrder;

  @override
  void initState() {
    super.initState();
    ref.read(quickOrderLearningProvider).isEnabled().then((on) {
      if (mounted) setState(() => _autoOrder = on);
    });
  }

  void _setAutoOrder(bool on) {
    setState(() => _autoOrder = on);
    ref.read(quickOrderLearningProvider).setEnabled(on);
  }

  void _keepOne() => showAppSnackOf(
    context,
    AppLocalizations.of(context)!.quickKeepOne,
    replace: true,
  );

  void _toggle(String id) {
    if (!_ctrl.toggle(id)) _keepOne();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final visible = ref.watch(quickCategoriesProvider(_kind));
    final visibleIds = {for (final c in visible) c.id};
    final catalog = catalogFor(_kind);
    final groups = [
      for (final g in QuickGroup.values)
        if (catalog.any((c) => c.group == g)) g,
    ];

    Widget section(String title, String hint) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            keepAll(hint),
            style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.quickEditCategories)),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<QuickMoneyKind>(
                  segments: [
                    ButtonSegment(
                      value: QuickMoneyKind.expense,
                      label: Text(l.expenseLabel),
                    ),
                    ButtonSegment(
                      value: QuickMoneyKind.income,
                      label: Text(l.incomeLabel),
                    ),
                  ],
                  selected: {_kind},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _kind = s.first),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: section(l.quickVisibleSection, l.quickVisibleHint),
          ),
          SliverToBoxAdapter(
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              value: _autoOrder ?? true,
              onChanged: _autoOrder == null ? null : _setAutoOrder,
              title: Text(keepAll(l.quickAutoOrder)),
              subtitle: Text(keepAll(l.quickAutoOrderHint)),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: SliverReorderableList(
              itemCount: visible.length,
              onReorderItem: _ctrl.move,
              proxyDecorator: (child, index, animation) => Material(
                elevation: 4,
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: child,
              ),
              itemBuilder: (context, i) {
                final c = visible[i];
                return _VisibleRow(
                  key: ValueKey('${_kind.name}/${c.id}'),
                  index: i,
                  count: visible.length,
                  category: c,
                  label: quickCategoryLabel(l, c),
                  onRemove: () {
                    if (!_ctrl.remove(c.id)) _keepOne();
                  },
                  onMove: (to) => _ctrl.move(i, to),
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(l.quickResetDefaults),
                  onPressed: _ctrl.reset,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(child: section(l.quickAddSection, l.quickAddHint)),
          for (final g in groups)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quickGroupLabel(l, g),
                      style: tt.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in catalog)
                          if (c.group == g)
                            FilterChip(
                              avatar: Icon(c.icon, size: 18),
                              label: Text(quickCategoryLabel(l, c)),
                              selected: visibleIds.contains(c.id),
                              showCheckmark: false,
                              onSelected: (_) => _toggle(c.id),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }
}

/// 보이는 분류 한 줄 — 아이콘·이름·빼기·끌기 손잡이. 스크린리더에는 위·아래로 옮기기
/// 동작을 붙인다(끌기를 못 쓰는 사용자용).
class _VisibleRow extends StatelessWidget {
  const _VisibleRow({
    super.key,
    required this.index,
    required this.count,
    required this.category,
    required this.label,
    required this.onRemove,
    required this.onMove,
  });

  final int index;
  final int count;
  final QuickCategory category;
  final String label;
  final VoidCallback onRemove;

  /// 옮긴 뒤의 자리로 받는다.
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      customSemanticsActions: {
        if (index > 0)
          CustomSemanticsAction(label: l.quickMoveUp): () => onMove(index - 1),
        if (index < count - 1)
          CustomSemanticsAction(label: l.quickMoveDown): () =>
              onMove(index + 1),
      },
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 8),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surfaceContainerHighest,
            ),
            child: Icon(
              category.icon,
              size: 22,
              color: scheme.onSurfaceVariant,
            ),
          ),
          title: Text(label),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: l.quickRemoveCategory(label),
                icon: const Icon(Icons.remove_circle_outline_rounded),
                onPressed: count > 1 ? onRemove : null,
              ),
              // 마우스로도 바로 끌린다(누르고 움직이면 시작). 툴팁은 달지 않는다 —
              // 터치에서 길게 누르기를 툴팁이 가져간다.
              ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Semantics(
                    label: l.quickReorder(label),
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

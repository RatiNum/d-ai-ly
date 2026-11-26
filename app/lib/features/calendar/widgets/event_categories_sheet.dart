import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/event_categories.dart';

/// 일정 분류와 색 고치기(2026-11-26) — 이름을 바꾸고, 색 동그라미를 눌러 색을 고르고, 지우고,
/// 새 분류를 더한다. 캘린더 메뉴와 일정 폼의 팔레트 버튼에서 연다.
class EventCategoriesSheet extends ConsumerStatefulWidget {
  const EventCategoriesSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const EventCategoriesSheet(),
  );

  @override
  ConsumerState<EventCategoriesSheet> createState() =>
      _EventCategoriesSheetState();
}

class _EventCategoriesSheetState extends ConsumerState<EventCategoriesSheet> {
  final _newName = TextEditingController();

  /// 색을 고르는 중인 분류.
  String? _picking;

  @override
  void dispose() {
    _newName.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final added = await ref
        .read(eventCategoriesProvider.notifier)
        .add(_newName.text);
    if (added != null && mounted) {
      _newName.clear();
      setState(() => _picking = added.key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final categories = ref.watch(eventCategoriesProvider);
    final ctrl = ref.read(eventCategoriesProvider.notifier);
    final full = categories.length >= EventCategoriesController.maxCount;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            l.catTitle,
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            keepAll(l.catLead),
            style: AppType.size(
              tt.bodySmall,
            ).copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          for (final c in categories) ...[
            Container(
              key: Key('cat-row-${c.key}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppLines.soft(scheme)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: l.catPickColor,
                        onPressed: () => setState(
                          () => _picking = _picking == c.key ? null : c.key,
                        ),
                        icon: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: c.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: TextFormField(
                          key: Key('cat-name-${c.key}'),
                          initialValue: c.label(l),
                          maxLength: 12,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            filled: false,
                            isDense: true,
                            counterText: '',
                          ),
                          onChanged: (v) {
                            if (v.trim().isNotEmpty) {
                              ctrl.update(c.copyWith(name: v.trim()));
                            }
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: l.catDelete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: categories.length <= 1
                            ? null
                            : () => ctrl.remove(c.key),
                      ),
                    ],
                  ),
                  if (_picking == c.key)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final p in eventCategoryPalette)
                            Semantics(
                              button: true,
                              selected: p == c.color,
                              label: l.catPickColor,
                              child: InkWell(
                                key: Key(
                                  'cat-color-${c.key}-${p.toARGB32().toRadixString(16)}',
                                ),
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  ctrl.update(c.copyWith(color: p));
                                  setState(() => _picking = null);
                                },
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: p,
                                    shape: BoxShape.circle,
                                    border: p == c.color
                                        ? Border.all(
                                            color: scheme.onSurface,
                                            width: 2.5,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('cat-new'),
                  controller: _newName,
                  enabled: !full,
                  maxLength: 12,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    hintText: full ? l.catFull : l.catNewHint,
                    isDense: true,
                    border: const OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: full ? null : _add,
                child: Text(l.catAdd),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

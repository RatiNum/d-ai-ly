import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/time_patterns.dart';
import '../suggestion_actions.dart';
import '../suggestion_providers.dart';

/// 홈의 시간대 예측 카드 — "평소 이 시간쯤 — 점심 식비 9,000원 기록할까요?".
/// [기록]은 바로 저장(되돌리기 스낵바), [오늘은 아니에요]는 오늘만 숨긴다. 띄울 것이
/// 없으면 자리를 차지하지 않는다.
class TimePatternCard extends ConsumerWidget {
  const TimePatternCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patterns =
        ref.watch(timePatternSuggestionsProvider).valueOrNull ?? const [];
    if (patterns.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, p) in patterns.indexed) ...[
              if (i > 0) const Divider(height: 8),
              _PatternRow(key: ValueKey(p.key), pattern: p),
            ],
          ],
        ),
      ),
    );
  }
}

class _PatternRow extends StatefulWidget {
  const _PatternRow({super.key, required this.pattern});

  final TimePattern pattern;

  @override
  State<_PatternRow> createState() => _PatternRowState();
}

class _PatternRowState extends State<_PatternRow> {
  /// 저장·숨기기 중에는 버튼을 막는다(연타로 두 번 저장되지 않게).
  bool _busy = false;

  Future<void> _run(
    Future<void> Function(BuildContext, TimePattern) action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    await action(context, widget.pattern);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final p = widget.pattern;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.schedule_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  keepAll(
                    l.timePatternPrompt(
                      slotLabel(l, p.slot),
                      patternWhat(l, p),
                      l.amountWon(p.amount),
                    ),
                  ),
                  style: AppType.size(
                    tt.bodyMedium,
                  ).copyWith(color: scheme.onSurface),
                ),
              ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 4,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _run(dismissTimePattern),
              child: Text(l.timePatternNotToday),
            ),
            FilledButton.tonal(
              onPressed: _busy ? null : () => _run(recordTimePattern),
              child: Text(l.timePatternRecord),
            ),
          ],
        ),
      ],
    );
  }
}

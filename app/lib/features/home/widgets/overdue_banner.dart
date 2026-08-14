import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/today_provider.dart';

/// 기한 지난 미완료 태스크가 있으면 홈 상단에 배너 표시.
/// Todoist 식 '오늘로 재조정' 원탭 액션을 함께 제공한다.
class OverdueBanner extends ConsumerWidget {
  const OverdueBanner({super.key});

  Future<void> _moveAllToToday(BuildContext context, WidgetRef ref) async {
    HapticFeedback.selectionClick();
    final l = AppLocalizations.of(context)!;
    final n = await rescheduleOverdueToToday();
    if (!context.mounted) return;
    // 배너 소멸 + 홈 '오늘 할 일' 카드에 즉시 반영.
    invalidateTaskRelated(ref);
    // 여러 목표의 scheduled_date 를 일괄 변경했으므로 keep-alive 인
    // tasksProvider family 전체를 무효화(목표 탭 D+n 칩·스트릭 스테일 방지).
    ref.invalidate(tasksProvider);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l.overdueMovedN(n)),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overdue = ref.watch(overdueTasksProvider);
    final list = overdue.asData?.value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: ListTile(
        leading: Icon(Icons.warning_amber, color: scheme.onErrorContainer),
        title: Text(
          AppLocalizations.of(context)!.overdueBannerN(list.length),
          style: TextStyle(
            color: scheme.onErrorContainer,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          (list.first['title'] as String?) ?? '',
          style: TextStyle(color: scheme.onErrorContainer),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.onErrorContainer.withValues(alpha: 0.12),
            foregroundColor: scheme.onErrorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () => _moveAllToToday(context, ref),
          child: Text(
            AppLocalizations.of(context)!.overdueMoveToday,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/today_provider.dart';
import '../../../shared/app_snack.dart';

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
    showAppSnackOf(context, l.overdueMovedN(n), replace: true);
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
          // 보이는 버튼은 촘촘하게(높이 32) 두고 탭 영역만 48 로. 촘촘한 밀도(compact)
          // 로 줄이면 탭 영역까지 40 으로 줄었다 — 데스크톱은 테마 밀도가 compact 라
          // 밀도는 standard 로 못 박는다.
          style: FilledButton.styleFrom(
            backgroundColor: scheme.onErrorContainer.withValues(alpha: 0.12),
            foregroundColor: scheme.onErrorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(56, 32),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: () => _moveAllToToday(context, ref),
          child: Text(
            AppLocalizations.of(context)!.overdueMoveToday,
            style: AppType.size(
              Theme.of(context).textTheme.bodyMedium,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

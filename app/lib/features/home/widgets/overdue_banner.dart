import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';

/// 기한 지난 미완료 태스크가 있으면 홈 상단에 배너 표시.
class OverdueBanner extends ConsumerWidget {
  const OverdueBanner({super.key});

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
          style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          (list.first['title'] as String?) ?? '',
          style: TextStyle(color: scheme.onErrorContainer),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

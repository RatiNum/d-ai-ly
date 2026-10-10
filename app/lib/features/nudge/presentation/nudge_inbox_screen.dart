import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/nudge_provider.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/empty_state.dart';

/// 넛지 알림 이력(인박스). 읽음 처리 지원.
class NudgeInboxScreen extends ConsumerWidget {
  const NudgeInboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nudges = ref.watch(nudgeLogProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.nudgeTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: l.markAllRead,
            onPressed: () async {
              await ref.read(nudgeRepositoryProvider).markAllRead();
              ref.invalidate(nudgeLogProvider);
              ref.invalidate(unreadNudgeCountProvider);
            },
          ),
        ],
      ),
      body: nudges.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.notifications_none,
              title: l.nudgeEmptyTitle,
              subtitle: l.nudgeEmptySub,
            );
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final n = list[i];
              final read = n['is_read'] == 1;
              return ListTile(
                leading: Icon(
                  read ? Icons.notifications_none : Icons.notifications_active,
                  color: read
                      ? Colors.grey
                      : Theme.of(context).colorScheme.primary,
                ),
                // 코치가 보낸 문장 — 어절 단위로 줄을 바꾼다.
                title: Text(keepAll(n['message'] as String? ?? '')),
                subtitle: Text(
                  (n['sent_at'] as String? ?? '')
                      .replaceFirst('T', ' ')
                      .split('.')
                      .first,
                ),
                onTap: read
                    ? null
                    : () async {
                        await ref
                            .read(nudgeRepositoryProvider)
                            .markRead(n['id'] as int);
                        ref.invalidate(nudgeLogProvider);
                        ref.invalidate(unreadNudgeCountProvider);
                      },
              );
            },
          );
        },
      ),
    );
  }
}

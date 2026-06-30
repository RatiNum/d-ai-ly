import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/nudge_provider.dart';
import '../../../shared/widgets/empty_state.dart';

/// 넛지 알림 이력(인박스). 읽음 처리 지원.
class NudgeInboxScreen extends ConsumerWidget {
  const NudgeInboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nudges = ref.watch(nudgeLogProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('넛지'),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: '모두 읽음',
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
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none,
              title: '받은 넛지가 없어요',
              subtitle: '목표를 며칠 미뤄두면 코치가 살짝 알려줘요.',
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
                  color: read ? Colors.grey : Theme.of(context).colorScheme.primary,
                ),
                title: Text(n['message'] as String? ?? ''),
                subtitle: Text((n['sent_at'] as String? ?? '').replaceFirst('T', ' ').split('.').first),
                onTap: read
                    ? null
                    : () async {
                        await ref.read(nudgeRepositoryProvider).markRead(n['id'] as int);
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

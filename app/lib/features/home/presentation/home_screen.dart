import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/nudge_provider.dart';
import '../../nudge/presentation/nudge_inbox_screen.dart';
import '../../search/presentation/search_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../../shared/widgets/type_badge.dart';
import '../widgets/hero_card.dart';
import '../widgets/overdue_banner.dart';
import '../widgets/xp_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    final unread = ref.watch(unreadNudgeCountProvider).asData?.value ?? 0;
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('D-AI-LY'),
        actions: [
          IconButton(
            icon: unread > 0
                ? Badge(
                    label: Text('$unread'),
                    child: const Icon(Icons.notifications),
                  )
                : const Icon(Icons.notifications_none),
            tooltip: l.tooltipNudge,
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const NudgeInboxScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: l.tooltipSearch,
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: l.tooltipSettings,
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(l.loadFailed('$e'))),
        data: (list) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
            children: [
              const HomeHeroCard(),
              const SizedBox(height: 12),
              const OverdueBanner(),
              const XpCard(),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)!.homeGoalsSection,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(AppLocalizations.of(context)!.homeEmpty),
                )
              else
                for (final g in list)
                  Card(
                    child: ListTile(
                      leading: TypeBadge(type: g['type'] as String? ?? ''),
                      title: Text(
                        g['title'] as String? ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: LinearProgressIndicator(
                          value:
                              ((g['progress'] as num?)?.toDouble() ?? 0) / 100,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      trailing: Text(
                        '${((g['progress'] as num?)?.round() ?? 0)}%',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

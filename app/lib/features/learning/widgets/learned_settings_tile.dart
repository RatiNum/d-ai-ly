import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../learning_registry.dart';
import '../presentation/learned_screen.dart';

/// 설정 > D-AI-LY가 배운 것 — 켜 둔 학습 수를 보여 주고 배운 것 화면을 연다.
class LearnedSettingsTile extends ConsumerWidget {
  const LearnedSettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final count = ref.watch(learningEnabledCountProvider).valueOrNull;
    return ListTile(
      leading: const Icon(Icons.auto_awesome_outlined),
      title: Text(l.learnedTitle),
      subtitle: Text(
        keepAll(switch (count) {
          null => l.learnedSettingsSub,
          0 => l.learnedSettingsAllOff,
          final n => l.learnedSettingsCount(n),
        }),
      ),
      onTap: () => LearnedScreen.open(context),
    );
  }
}

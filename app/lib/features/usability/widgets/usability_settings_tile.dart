import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../presentation/usability_results_screen.dart';
import '../usability_controller.dart';

/// 설정 > 사용성 측정 — 켜면 앱 위에 측정 패널이 뜨고, 아래에 결과 화면 줄이 생긴다.
/// 진단 로그·시연용 데이터 옆(운영·점검 묶음)에 둔다.
class UsabilitySettingsTile extends ConsumerWidget {
  const UsabilitySettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final state = ref.watch(usabilityControllerProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.timer_outlined),
          title: Text(l.usabilityMode),
          subtitle: Text(keepAll(l.usabilityModeSub)),
          value: state.enabled,
          onChanged: state.loaded
              ? (v) =>
                    ref.read(usabilityControllerProvider.notifier).setEnabled(v)
              : null,
        ),
        if (state.enabled || state.attempts.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: Text(l.usabilityResults),
            subtitle: Text(keepAll(l.usabilityResultsSub)),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const UsabilityResultsScreen(),
              ),
            ),
          ),
      ],
    );
  }
}

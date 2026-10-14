import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/app_prefs.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/keep_all.dart';

/// 설정 > 최근 입력 제안(기본 on). 끄면 입력바의 칩·이어 쓰기 제안이 바로 사라진다.
class InputSuggestionsTile extends ConsumerWidget {
  const InputSuggestionsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final enabled = ref.watch(inputSuggestionsEnabledProvider).asData?.value;
    return SwitchListTile(
      secondary: const Icon(Icons.history_rounded),
      title: Text(l.setInputSuggestions),
      subtitle: Text(keepAll(l.setInputSuggestionsSub)),
      value: enabled ?? true,
      onChanged: enabled == null
          ? null
          : (v) async {
              await AppPrefs().setInputSuggestions(v);
              ref.invalidate(inputSuggestionsEnabledProvider);
            },
    );
  }
}

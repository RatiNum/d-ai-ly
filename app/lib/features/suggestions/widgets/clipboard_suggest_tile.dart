import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../clipboard_offer.dart';
import '../data/clipboard_suggest.dart';

/// 설정 > 복사한 문장 제안(기본 on). 끄면 클립보드를 읽지 않고 떠 있던 제안도 내린다.
class ClipboardSuggestTile extends ConsumerWidget {
  const ClipboardSuggestTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final enabled = ref.watch(clipboardSuggestEnabledProvider).valueOrNull;
    return SwitchListTile(
      secondary: const Icon(Icons.content_paste_rounded),
      title: Text(l.setClipboardSuggest),
      subtitle: Text(keepAll(l.setClipboardSuggestSub)),
      value: enabled ?? true,
      onChanged: enabled == null
          ? null
          : (v) async {
              await const ClipboardSuggestPrefs().setEnabled(v);
              if (!v) ref.read(clipboardOfferProvider.notifier).dismiss();
              ref.invalidate(clipboardSuggestEnabledProvider);
            },
    );
  }
}

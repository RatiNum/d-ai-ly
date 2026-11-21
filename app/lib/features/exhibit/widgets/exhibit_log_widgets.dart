import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../settings/presentation/share_origin.dart';
import '../exhibit_controller.dart';

/// 설정 > 전시 기록 — 켜기, 남은 건수, 내보내기·지우기. 사용성 측정 옆(운영·점검 묶음).
class ExhibitLogSettingsTile extends ConsumerWidget {
  const ExhibitLogSettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final state = ref.watch(exhibitLogControllerProvider);
    final has = state.inputs + state.fixes > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.fiber_manual_record_outlined),
          title: Text(l.exhibitLog),
          subtitle: Text(keepAll(l.exhibitLogSub)),
          value: state.enabled,
          onChanged: state.loaded
              ? (v) => ref
                    .read(exhibitLogControllerProvider.notifier)
                    .setEnabled(v)
              : null,
        ),
        if (state.enabled || has)
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: Text(l.exhibitLogExport),
            subtitle: Text(l.exhibitLogCount(state.inputs, state.fixes)),
            enabled: has,
            onTap: has ? () => _export(context, ref) : null,
            trailing: IconButton(
              tooltip: l.exhibitLogClear,
              icon: const Icon(Icons.delete_outline),
              onPressed: has ? () => _clear(context, ref) : null,
            ),
          ),
      ],
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final origin = sharePopoverOrigin(context);
    try {
      final files = await ref
          .read(exhibitLogControllerProvider.notifier)
          .writeExport();
      await Share.shareXFiles(
        [for (final f in files) XFile(f.path, mimeType: 'application/json')],
        subject: 'D-AI-LY exhibition log',
        sharePositionOrigin: origin,
      );
    } catch (e) {
      debugPrint('exhibit export failed: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.exhibitLogClearTitle),
        content: Text(keepAll(l.exhibitLogClearBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(MaterialLocalizations.of(c).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l.exhibitLogClear),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(exhibitLogControllerProvider.notifier).clear();
    showAppSnack(messenger, l.exhibitLogCleared, replace: true);
  }
}

/// 전시 기록이 켜져 있으면 화면 위에 작은 표시를 띄운다 — 관람객이 자기 문장이 기록된다는
/// 것을 알 수 있게. 표시는 누를 수 없다(아래 화면 조작을 가리지 않는다).
///
/// 앱 루트에 두어 전시 기록 컨트롤러가 앱을 켜자마자 살아 있게 하는 역할도 한다.
class ExhibitLayer extends ConsumerWidget {
  const ExhibitLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(exhibitLogControllerProvider.select((s) => s.enabled));
    if (!on) return child;
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (l != null)
          Positioned(
            top: 0,
            right: 0,
            child: SafeArea(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.92,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: scheme.error),
                          const SizedBox(width: 6),
                          Text(
                            l.exhibitLogBadge,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

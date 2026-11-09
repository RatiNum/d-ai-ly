import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../settings/presentation/share_origin.dart';
import '../data/usability_models.dart';
import '../data/usability_report.dart';
import '../usability_controller.dart';
import '../widgets/usability_labels.dart';

/// 측정 결과 — 입력 방식별 평균(성공한 시도)과 참가자별 시도 목록, CSV 내보내기·복사·지우기.
///
/// 표(DataTable)가 아니라 줄 목록이다 — 320dp·글자 200% 에서 열 13개 표는 읽을 수 없다.
/// 열이 다 있는 표는 CSV 로 꺼내 스프레드시트에서 본다.
class UsabilityResultsScreen extends ConsumerWidget {
  const UsabilityResultsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final attempts = ref.watch(
      usabilityControllerProvider.select((s) => s.attempts),
    );
    final korean = isKorean(context);
    final stats = statsByMethod(attempts);
    final byParticipant = attemptsByParticipant(attempts);
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.usabilityResults)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ExportButton(enabled: attempts.isNotEmpty),
                OutlinedButton.icon(
                  onPressed: attempts.isEmpty
                      ? null
                      : () => _copy(context, attempts),
                  icon: const Icon(Icons.copy),
                  label: Text(l.usabilityCopy),
                ),
                OutlinedButton.icon(
                  onPressed: attempts.isEmpty
                      ? null
                      : () => _clear(context, ref),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.usabilityClear),
                ),
              ],
            ),
          ),
          if (attempts.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                keepAll(l.usabilityEmpty),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            )
          else ...[
            header(l.usabilityByMethod),
            for (final s in stats)
              ListTile(
                title: Text(usabilityMethodLabel(l, s.method)),
                subtitle: Text(
                  l.usabilityStatLine(
                    s.count,
                    formatStat(s.meanTaps),
                    formatStat(s.medianTaps),
                    formatStat(s.meanSeconds),
                    formatStat(s.medianSeconds),
                  ),
                ),
              ),
            const Divider(),
            header(l.usabilityByParticipant),
            for (final MapEntry(key: who, value: list)
                in byParticipant.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(who, style: theme.textTheme.titleMedium),
              ),
              for (final a in list)
                ListTile(
                  leading: Icon(
                    a.success
                        ? Icons.check_circle_outline
                        : Icons.remove_circle_outline,
                    color: a.success
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  title: Text(
                    '${a.taskId}  ${usabilityTaskById(a.taskId)?.label(korean: korean) ?? ''}',
                  ),
                  subtitle: Text(attemptSummary(l, a)),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _copy(
    BuildContext context,
    List<UsabilityAttempt> attempts,
  ) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: usabilityCsv(attempts)));
    showAppSnack(messenger, l.usabilityCopied, replace: true);
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.usabilityClearTitle),
        content: Text(keepAll(l.usabilityClearBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.usabilityClear),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(usabilityControllerProvider.notifier).clear();
    showAppSnack(messenger, l.usabilityCleared, replace: true);
  }
}

/// CSV 파일을 임시 폴더에 쓰고 공유 시트로 내보낸다(백업 내보내기·진단 로그와 같은 길).
/// 진행자가 눌렀을 때만 기기 밖으로 나간다.
class _ExportButton extends ConsumerWidget {
  const _ExportButton({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    return FilledButton.tonalIcon(
      onPressed: enabled ? () => _export(context, ref) : null,
      icon: const Icon(Icons.ios_share),
      label: Text(l.usabilityExport),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    // async 갭 이전에 잡는다(iPad 팝오버 기준).
    final origin = sharePopoverOrigin(context);
    final attempts = ref.read(usabilityControllerProvider).attempts;
    try {
      final dir = await getTemporaryDirectory();
      final now = ref.read(usabilityClockProvider)();
      String two(int n) => n.toString().padLeft(2, '0');
      final name =
          'usability_${now.year}${two(now.month)}${two(now.day)}_'
          '${two(now.hour)}${two(now.minute)}.csv';
      final file = File(p.join(dir.path, name));
      await file.writeAsString(usabilityCsv(attempts, bom: true));
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: 'D-AI-LY usability',
        sharePositionOrigin: origin,
      );
    } catch (e) {
      debugPrint('usability export failed: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }
}

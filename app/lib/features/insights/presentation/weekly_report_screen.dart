import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/empty_state.dart';
import '../data/weekly_report.dart';
import '../data/weekly_stats.dart';

final weeklyReportStoreProvider = Provider((ref) => WeeklyReportStore());
final weeklyReportServiceProvider = Provider((ref) => WeeklyReportService());

final weeklyReportsProvider = FutureProvider<List<WeeklyReport>>(
  (ref) => ref.watch(weeklyReportStoreProvider).all(),
);

/// 주간 회고 — 최근 리포트를 위에서부터. '이번 주 지금까지 보기'로 진행 중인 주도 만든다.
class WeeklyReportScreen extends ConsumerStatefulWidget {
  const WeeklyReportScreen({super.key});

  @override
  ConsumerState<WeeklyReportScreen> createState() => _WeeklyReportScreenState();
}

class _WeeklyReportScreenState extends ConsumerState<WeeklyReportScreen> {
  bool _busy = false;

  Future<void> _thisWeek() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context)!;
    // 만드는 동안 화면을 나가도 목록은 새로 읽어야 한다(다시 열면 방금 만든 회고가 보이게).
    // 그때 ref 는 이미 버려져 쓸 수 없으니 컨테이너를 먼저 잡아 둔다.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _busy = true);
    try {
      final r = await container
          .read(weeklyReportServiceProvider)
          .generate(mondayOf(DateTime.now()));
      if (r == null) showAppSnack(messenger, l.reportNoData);
      container.invalidate(weeklyReportsProvider);
    } catch (e) {
      showAppSnack(messenger, l.loadFailed('$e'), tone: SnackTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final reports = ref.watch(weeklyReportsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.reportTitle)),
      body: reports.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              keepAll(l.loadFailed('$e')),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        // 비었으면 다른 빈 화면과 같은 꼴(아이콘·제목·안내)로, 위 버튼은 CTA 로 옮긴다.
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.insights_outlined,
                title: l.reportEmptyTitle,
                subtitle: l.reportEmpty,
                actionLabel: l.reportThisWeekSoFar,
                actionIcon: Icons.auto_awesome,
                actionBusy: _busy,
                onAction: _thisWeek,
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  listBottomPadding(context),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _busy ? null : _thisWeek,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome, size: 18),
                      label: Text(l.reportThisWeekSoFar),
                    ),
                  ),
                  for (final r in list) WeeklyReportCard(report: r),
                ],
              ),
      ),
    );
  }
}

class WeeklyReportCard extends StatelessWidget {
  const WeeklyReportCard({super.key, required this.report});

  final WeeklyReport report;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final s = report.stats;
    final fallback = templateReport(s, l, locale: locale);
    final summary = report.summary ?? fallback.summary;
    final suggestion = report.suggestion ?? fallback.suggestion;
    final md = DateFormat.MMMd(locale);
    final nf = NumberFormat.decimalPattern(locale);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${md.format(s.weekStart)} – ${md.format(s.weekEnd)}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!report.isFinal) ...[
                  const SizedBox(width: 8),
                  Chip(
                    label: Text(l.reportInProgress),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Stat(
                  label: l.reportStatSpend,
                  value: '${nf.format(s.expenseTotal.round())}${l.wonSuffix}',
                ),
                if (s.tasksPlanned > 0)
                  _Stat(
                    label: l.reportStatTasks,
                    value: '${s.tasksDone}/${s.tasksPlanned}',
                  ),
                if (s.moodAvg != null)
                  _Stat(
                    label: l.reportStatMood,
                    value: '${s.moodAvg!.toStringAsFixed(1)}/5',
                  ),
                if (s.eventsCount > 0)
                  _Stat(label: l.reportStatEvents, value: '${s.eventsCount}'),
              ],
            ),
            const SizedBox(height: 12),
            // 회고 문단은 어절 단위로 줄을 바꾼다(단어 가운데서 잘리지 않게).
            Text(keepAll(summary), style: const TextStyle(height: 1.5)),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.reportNextWeek,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    keepAll(suggestion),
                    style: TextStyle(color: scheme.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            if (report.summary == null) ...[
              const SizedBox(height: 8),
              Text(
                keepAll(l.reportFromTemplate),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

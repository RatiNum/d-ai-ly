import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../data/usability_models.dart';
import '../presentation/usability_results_screen.dart';
import '../usability_controller.dart';
import 'usability_labels.dart';

/// 사용성 측정 층 — 앱 전체(루트 내비게이터)를 감싼다.
///
/// · 탭 세기: 앱 위에 [Listener] 를 둔다. 포인터가 눌릴 때마다 알리기만 하고 제스처
///   경쟁에는 끼지 않아 앱의 버튼·스크롤·드래그가 그대로 동작한다. 측정 패널은 이
///   Listener 바깥(형제)에 있어 패널을 누른 것은 세지 않는다.
/// · 측정 패널: 켜져 있을 때만 앱 위에 떠 있다. 루트 내비게이터 위에 있으므로 간편
///   입력 시트·대화상자가 떠 있어도 끝내기·건너뛰기를 누를 수 있다. 시연 레이아웃(네 칸)과
///   폰 화면 모두 같은 층 하나다.
///
/// 나무 모양은 켜기와 무관하게 [child] 가 늘 첫 자리에 있다 — 켜고 끌 때 앱 상태가
/// 버려지지 않는다.
class UsabilityLayer extends ConsumerWidget {
  const UsabilityLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      usabilityControllerProvider.select((s) => s.enabled),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerDown: (_) =>
              ref.read(usabilityControllerProvider.notifier).noteTap(),
          child: child,
        ),
        if (enabled) const _PanelHost(),
      ],
    );
  }
}

/// 패널 전용 내비게이터 — 패널에서 여는 대화상자(참가자 직접 입력)·결과 화면이 뜰 자리.
///
/// 루트 내비게이터는 이 층 아래에 있어 패널의 context 로는 닿지 않는다. 패널 자체는
/// 막(barrier) 없는 [OverlayRoute] 라 패널 밖을 누르면 그대로 아래 앱에 닿는다.
class _PanelHost extends StatelessWidget {
  const _PanelHost();

  @override
  Widget build(BuildContext context) => HeroControllerScope.none(
    child: Navigator(
      // 켜는 순간 앱의 입력 초점을 가져가지 않는다.
      requestFocus: false,
      onGenerateInitialRoutes: (_, _) => [_PanelRoute()],
    ),
  );
}

class _PanelRoute extends OverlayRoute<void> {
  @override
  Iterable<OverlayEntry> createOverlayEntries() => [
    // 결과 화면이 덮는 동안에도 패널 상태(펼침·자리)를 지킨다.
    OverlayEntry(maintainState: true, builder: (_) => const UsabilityPanel()),
  ];
}

/// 떠 있는 측정 패널. 접으면 알약 하나(참가자·과제·재는 중이면 탭 수와 초), 펼치면
/// 참가자·과제 고르기와 시작/끝내기/건너뛰기. 알약을 끌어 옮길 수 있다.
///
/// 처음 자리는 오른쪽 위(앱 바 아래) — 아래쪽 입력바를 가리지 않는다. 펼친 카드도 화면
/// 아래 [_bottomClearance] 는 비워 둔다.
class UsabilityPanel extends ConsumerStatefulWidget {
  const UsabilityPanel({super.key});

  /// 접힌 알약(테스트가 찾는다).
  static const pillKey = ValueKey('usability-pill');

  @override
  ConsumerState<UsabilityPanel> createState() => _UsabilityPanelState();
}

class _UsabilityPanelState extends ConsumerState<UsabilityPanel> {
  static const _margin = 8.0;
  static const _topOffset = 64.0;

  /// 처음 자리 — 오른쪽 위는 화면 머리의 버튼(가계부 예산 연필)을 덮었다(11-12 리허설
  /// 관찰 2). 화면 높이의 40% 쯤, 머리 버튼과 아래 입력바 사이에 둔다. 끌어 옮길 수 있다.
  static double _defaultTop(Size area, EdgeInsets padding) =>
      math.max(padding.top + _topOffset, area.height * 0.4);
  static const _bottomClearance = 120.0;
  static const _maxCardWidth = 340.0;

  bool _open = false;

  /// 오른쪽 위 기준에서 끌어 옮긴 거리(오른쪽 여백·위 여백).
  double _right = _margin;
  double? _top;

  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker(ref.read(usabilityControllerProvider).isRunning);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// 재는 동안만 1초마다 다시 그린다(경과 초 표시).
  void _syncTicker(bool running) {
    if (running && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _drag(DragUpdateDetails d, Size area, double minTop) {
    final padding = MediaQuery.paddingOf(context);
    setState(() {
      _right = (_right - d.delta.dx)
          .clamp(0.0, math.max(0.0, area.width - 56))
          .toDouble();
      _top = ((_top ?? _defaultTop(area, padding)) + d.delta.dy)
          .clamp(minTop, math.max(minTop, area.height - 56 - _margin))
          .toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      usabilityControllerProvider.select((s) => s.isRunning),
      (_, running) => _syncTicker(running),
    );
    final state = ref.watch(usabilityControllerProvider);
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final minTop = padding.top;
        final double maxTop = math.max(minTop, area.height - 56 - _margin);
        final double top = (_top ?? _defaultTop(area, padding))
            .clamp(minTop, maxTop)
            .toDouble();
        final double width = math.min(
          math.max(0.0, area.width - 2 * _margin),
          _maxCardWidth,
        );
        final double pillRight = _right
            .clamp(0.0, math.max(0.0, area.width - 56))
            .toDouble();
        // 펼친 카드는 화면 밖으로 밀려나지 않게 오른쪽 여백을 줄인다.
        final double cardRight = math.min(
          pillRight,
          math.max(0.0, area.width - width),
        );
        // 펼친 카드는 위에서 연다 — 접힌 버튼 자리(화면 40%)에서 열면 좁은 화면에 들어가지
        // 않는다. 카드는 열려 있는 동안만 머리 버튼을 덮는다.
        final double cardTop = math.min(top, padding.top + _topOffset);
        final double maxHeight = math.max(
          160.0,
          area.height - cardTop - _bottomClearance,
        );
        return Stack(
          children: [
            Positioned(
              right: _open ? cardRight : pillRight,
              top: _open ? cardTop : top,
              child: _open
                  ? SizedBox(
                      width: width,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: maxHeight),
                        child: _card(context, state, area, minTop),
                      ),
                    )
                  : ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: width),
                      child: _pill(context, state, area, minTop),
                    ),
            ),
          ],
        );
      },
    );
  }

  int _elapsedSeconds(UsabilityState s) {
    final r = s.running;
    if (r == null) return 0;
    final d = ref.read(usabilityClockProvider)().difference(r.startedAt);
    return d.isNegative ? 0 : d.inSeconds;
  }

  Widget _pill(
    BuildContext context,
    UsabilityState s,
    Size area,
    double minTop,
  ) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final r = s.running;
    final last = s.last;
    final who = s.participant;
    final label = [
      ?(r?.participant ?? who),
      r?.taskId ?? s.taskId,
      if (r != null) l.usabilityLive(r.taps, _elapsedSeconds(s)),
    ].join(' · ');
    final IconData icon;
    if (r != null) {
      icon = Icons.fiber_manual_record;
    } else if (last != null && last.success) {
      icon = Icons.check_circle_outline;
    } else {
      icon = Icons.timer_outlined;
    }
    return Semantics(
      key: UsabilityPanel.pillKey,
      button: true,
      label: l.usabilityPanelOpen,
      child: GestureDetector(
        onPanUpdate: (d) => _drag(d, area, minTop),
        child: Material(
          color: scheme.inverseSurface,
          elevation: 6,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => setState(() => _open = true),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: r != null ? scheme.error : scheme.onInverseSurface,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: ExcludeSemantics(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onInverseSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    UsabilityState s,
    Size area,
    double minTop,
  ) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = ref.read(usabilityControllerProvider.notifier);
    final r = s.running;
    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 8,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 머리줄 — 끌어서 옮기고, 오른쪽 버튼으로 접는다.
          GestureDetector(
            onPanUpdate: (d) => _drag(d, area, minTop),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
              child: Row(
                children: [
                  Icon(Icons.drag_indicator, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l.usabilityMode,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: l.usabilityPanelClose,
                    icon: const Icon(Icons.close_fullscreen),
                    onPressed: () => setState(() => _open = false),
                  ),
                ],
              ),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: r == null
                  ? _setup(context, s, ctrl)
                  : _running(context, s, r, ctrl),
            ),
          ),
          // 시작·결과 버튼은 굴리지 않아도 늘 보이게 아래에 고정한다.
          if (r == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _setupActions(context, s, ctrl),
            ),
        ],
      ),
    );
  }

  Widget _running(
    BuildContext context,
    UsabilityState s,
    RunningAttempt r,
    UsabilityController ctrl,
  ) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final korean = isKorean(context);
    final task = usabilityTaskById(r.taskId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${r.participant} · ${r.taskId}',
          style: theme.textTheme.labelLarge,
        ),
        if (task != null) ...[
          const SizedBox(height: 4),
          Text(task.label(korean: korean), style: theme.textTheme.titleSmall),
        ],
        const SizedBox(height: 12),
        Text(
          l.usabilityLive(r.taps, _elapsedSeconds(s)),
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: ctrl.stop,
              icon: const Icon(Icons.stop),
              label: Text(l.usabilityStop),
            ),
            OutlinedButton.icon(
              onPressed: ctrl.skip,
              icon: const Icon(Icons.skip_next),
              label: Text(l.usabilitySkip),
            ),
          ],
        ),
      ],
    );
  }

  Widget _setup(
    BuildContext context,
    UsabilityState s,
    UsabilityController ctrl,
  ) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final korean = isKorean(context);
    final last = s.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.usabilityParticipant, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in s.participants)
              ChoiceChip(
                label: Text(p),
                selected: p == s.participant,
                onSelected: (_) => ctrl.selectParticipant(p),
              ),
            ActionChip(
              avatar: const Icon(Icons.person_add_alt, size: 18),
              label: Text(l.usabilityNextParticipant),
              onPressed: ctrl.addParticipant,
            ),
            ActionChip(
              avatar: const Icon(Icons.edit_outlined, size: 18),
              label: Text(l.usabilityEnterParticipant),
              onPressed: () => _enterParticipant(context, ctrl),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(l.usabilityTask, style: theme.textTheme.labelLarge),
        for (final t in usabilityTasks)
          MergeSemantics(
            child: Semantics(
              selected: t.id == s.taskId,
              inMutuallyExclusiveGroup: true,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                leading: Icon(
                  t.id == s.taskId
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text('${t.id}  ${t.label(korean: korean)}'),
                onTap: () => ctrl.selectTask(t.id),
              ),
            ),
          ),
        if (last != null) ...[
          const SizedBox(height: 4),
          Text(
            '${last.participant} · ${last.taskId} — ${attemptSummary(l, last)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _setupActions(
    BuildContext context,
    UsabilityState s,
    UsabilityController ctrl,
  ) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 참가자를 고르면 안내가 사라지는데, 자리는 남겨 [시작]이 위로 올라가지 않게 한다
        // (11-12 리허설 관찰 2 — 이전 자리를 누르면 빈 곳이 눌렸다).
        Visibility(
          visible: s.participant == null,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              l.usabilityParticipantNeeded,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        FilledButton.icon(
          onPressed: s.participant == null
              ? null
              : () {
                  ctrl.start();
                  // 참가자가 앱을 가리지 않고 쓰도록 바로 접는다.
                  setState(() => _open = false);
                },
          icon: const Icon(Icons.play_arrow),
          label: Text(l.usabilityStart),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              // 패널 내비게이터 위의 화면이라 스낵바 자리를 따로 둔다(시연 레이아웃의
              // 바탕 Scaffold 와 같은 메신저를 쓰면 두 군데 뜬다).
              builder: (_) =>
                  const ScaffoldMessenger(child: UsabilityResultsScreen()),
            ),
          ),
          icon: const Icon(Icons.table_chart_outlined),
          label: Text(l.usabilityResults),
        ),
      ],
    );
  }

  Future<void> _enterParticipant(
    BuildContext context,
    UsabilityController ctrl,
  ) async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => const _ParticipantDialog(),
    );
    if (id != null) await ctrl.selectParticipant(id);
  }
}

/// 참가자 id 직접 입력. 입력 컨트롤러는 대화상자가 닫히는 애니메이션이 끝난 뒤에 버린다.
class _ParticipantDialog extends StatefulWidget {
  const _ParticipantDialog();

  @override
  State<_ParticipantDialog> createState() => _ParticipantDialogState();
}

class _ParticipantDialogState extends State<_ParticipantDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.usabilityParticipant),
      content: TextField(
        controller: _text,
        autofocus: true,
        decoration: InputDecoration(hintText: l.usabilityParticipantHint),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _text.text),
          child: Text(l.commonSave),
        ),
      ],
    );
  }
}

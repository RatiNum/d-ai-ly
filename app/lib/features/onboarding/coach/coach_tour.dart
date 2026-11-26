import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/demo_flags.dart';
import '../../../core/constants/usertest_flag.dart';
import '../../../core/theme/accent_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';

/// 화면 짚어 주기(2026-11-26) — 화면을 어둡게 하고 설명할 것 하나만 밝게 남겨, 그것이
/// 무엇을 하고 어떻게 쓰는지 바로 옆에 적는다.
///
/// 글로만 된 여섯 쪽 설명서보다 직관적이라는 의견에 따라, 처음 온보딩은 앱 소개 한 쪽으로
/// 줄이고 자세한 설명은 탭에 처음 들어올 때 여기서 한다. 대상은 입력바의 네 가지(입력창·+·
/// 사진·마이크)뿐이다 — 메뉴·설정처럼 이름이 붙어 있는 것은 따로 짚지 않는다.
///
/// 지금은 웹 사용자 테스트 빌드에서만 켠다. MacBook 전시 앱(시연 레이아웃)에서 갑자기 뜨면
/// 시연을 가린다.
bool coachTourEnabled() =>
    debugCoachTourEnabled ?? (kUserTestBuild && !demoStage);

/// 테스트에서 켜고 끈다(null 이면 빌드 설정을 따른다).
@visibleForTesting
bool? debugCoachTourEnabled;

/// 짚을 수 있는 곳 — 셸(탭 하나)마다 하나씩 만들어 입력바에 건네고, 탭 화면 안의 자리는
/// [CoachAnchor] 가 이름으로 걸어 둔다. 시연 레이아웃은 셸이 넷이라 전역 키를 쓰면 겹친다.
class CoachTargets {
  /// 입력바 전체(위의 칩 줄 포함).
  final bar = GlobalKey(debugLabel: 'coach-bar');
  final plus = GlobalKey(debugLabel: 'coach-plus');
  final photo = GlobalKey(debugLabel: 'coach-photo');
  final mic = GlobalKey(debugLabel: 'coach-mic');

  final _anchors = <String, GlobalKey>{};

  /// 탭 화면 안의 자리(예: 'home.level'). 처음 부를 때 만든다.
  GlobalKey anchor(String id) =>
      _anchors.putIfAbsent(id, () => GlobalKey(debugLabel: 'coach-$id'));

  /// [key] 가 탭 화면 안의 자리인가(입력바 버튼이 아니라).
  bool isAnchor(GlobalKey key) => _anchors.containsValue(key);
}

/// 셸이 아래로 내려 주는 [CoachTargets] — 탭 화면의 [CoachAnchor] 가 찾는다.
class CoachTargetsScope extends InheritedWidget {
  const CoachTargetsScope({
    super.key,
    required this.targets,
    required super.child,
  });

  final CoachTargets targets;

  static CoachTargets? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CoachTargetsScope>()?.targets;

  @override
  bool updateShouldNotify(CoachTargetsScope oldWidget) =>
      oldWidget.targets != targets;
}

/// 탭 화면 안에서 짚어 줄 자리에 이름을 건다. 셸 밖(테스트·다른 화면)에서는 그대로 그린다.
class CoachAnchor extends StatelessWidget {
  const CoachAnchor({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final targets = CoachTargetsScope.maybeOf(context);
    if (targets == null) return child;
    return KeyedSubtree(key: targets.anchor(id), child: child);
  }
}

/// 한 번 짚기 — 대상, 제목, 설명, 예시 문장(있으면).
class CoachStep {
  const CoachStep({
    required this.target,
    required this.icon,
    required this.title,
    required this.body,
    this.examples = const [],
  });

  final GlobalKey target;
  final IconData icon;
  final String title;
  final String body;
  final List<String> examples;

  /// 대상이 지금 화면에 그려져 있나(사진 버튼은 글을 치는 동안·글자를 못 읽는 기기에서 없다).
  bool get visible {
    final box = target.currentContext?.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize;
  }
}

/// 탭마다 한 번만 — 본 탭은 기기에 적어 둔다.
class CoachTourStore {
  static String _key(String tab) => 'coach_tour_seen_v1_$tab';

  Future<bool> seen(String tab) async =>
      (await SharedPreferences.getInstance()).getBool(_key(tab)) ?? false;

  Future<void> markSeen(String tab) async =>
      (await SharedPreferences.getInstance()).setBool(_key(tab), true);
}

/// 셸이 아래로 내려 주는 '다시 보기' — 메뉴의 '사용법 다시 보기'가 부른다.
class CoachTourScope extends InheritedWidget {
  const CoachTourScope({super.key, required this.replay, required super.child});

  /// 지금 탭의 짚어 주기를 처음부터 다시 띄운다.
  final VoidCallback replay;

  static CoachTourScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoachTourScope>();

  @override
  bool updateShouldNotify(CoachTourScope oldWidget) =>
      oldWidget.replay != replay;
}

/// 짚어 주기를 띄우고 끝날 때까지 기다린다. 보이지 않는 대상은 건너뛴다.
///
/// [dockHeight] 는 아래 입력바·탭 막대가 가리는 높이 — 탭 화면 안의 대상이 그 밑에 있으면
/// 먼저 굴려서 보이게 한다.
Future<void> showCoachTour(
  BuildContext context,
  List<CoachStep> steps, {
  double dockHeight = 0,
}) async {
  final shown = steps.where((s) => s.visible).toList();
  if (shown.isEmpty) return;
  await Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, _, _) =>
          CoachOverlay(steps: shown, dockHeight: dockHeight),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// 어두운 막 + 대상 자리의 구멍 + 설명 카드. 막 어디를 눌러도 다음으로 넘어간다.
class CoachOverlay extends StatefulWidget {
  const CoachOverlay({super.key, required this.steps, this.dockHeight = 0});

  final List<CoachStep> steps;

  /// 아래에서 화면을 가리는 높이(입력바 + 탭 막대).
  final double dockHeight;

  @override
  State<CoachOverlay> createState() => _CoachOverlayState();
}

class _CoachOverlayState extends State<CoachOverlay> {
  int _index = 0;
  Rect? _hole;

  CoachStep get _step => widget.steps[_index];
  bool get _last => _index == widget.steps.length - 1;

  void _next() {
    if (_last) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _index++);
  }

  void _prev() {
    if (_index > 0) setState(() => _index--);
  }

  void _close() => Navigator.of(context).pop();

  /// 스크롤해서 보이게 한 단계(같은 단계에서 두 번 굴리지 않는다).
  int _scrolledFor = -1;

  /// 대상의 자리를 이 막의 좌표로 옮겨 잰다. 창 크기가 바뀌어도 다시 잰다(build 마다).
  /// 대상이 화면 밖이거나 아래 입력바·탭 막대에 가려 있으면 먼저 굴려서 보이게 한다.
  void _measure() {
    if (!mounted) return;
    final me = context.findRenderObject();
    final targetContext = _step.target.currentContext;
    final target = targetContext?.findRenderObject();
    if (me is! RenderBox || !me.hasSize) return;
    if (target is! RenderBox || !target.attached || !target.hasSize) {
      // 짚는 사이 대상이 사라졌으면(글을 쳐 사진 버튼이 숨는 등) 건너뛴다.
      _next();
      return;
    }
    final topLeft = me.globalToLocal(target.localToGlobal(Offset.zero));
    final rect = topLeft & target.size;
    if (_scrolledFor != _index && _hidden(rect, me.size)) {
      _scrolledFor = _index;
      Scrollable.ensureVisible(
        targetContext!,
        alignment: 0.3,
        duration: Duration.zero,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
      return;
    }
    final hole = rect.inflate(6);
    if (hole != _hole) setState(() => _hole = hole);
  }

  /// 대상이 화면 위로 벗어났거나, 아래 입력바·탭 막대([CoachOverlay.dockHeight])에
  /// 가려졌나. 입력바 안의 대상(+·사진·마이크)은 가려진 것이 아니다.
  bool _hidden(Rect rect, Size area) {
    final dockTop = area.height - widget.dockHeight;
    // 독 안에 통째로 든 것은 입력바의 버튼이다(화면 아래로 벗어난 카드와 구별).
    final inDock = rect.top >= dockTop - 1 && rect.bottom <= area.height + 1;
    if (inDock) return false;
    return rect.top < 0 || rect.bottom > dockTop;
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final l = AppLocalizations.of(context)!;
    final accent = AccentColors.of(context);
    final size = MediaQuery.sizeOf(context);
    final hole = _hole;
    final scrim = Colors.black.withValues(alpha: 0.72);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _close,
        const SingleActivator(LogicalKeyboardKey.arrowRight): _next,
        const SingleActivator(LogicalKeyboardKey.enter): _next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _prev,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              // 막 — 누르면 다음. 구멍 둘레에 포인트 색 고리를 둘러 '여기'를 또렷이 한다.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _next,
                  // 첫 프레임은 아직 재기 전이라 구멍 없이 막만 칠한다. 잰 뒤로는 단계를
                  // 옮길 때 구멍이 다음 자리로 미끄러져 간다.
                  child: hole == null
                      ? CustomPaint(
                          painter: _ScrimPainter(
                            hole: null,
                            scrim: scrim,
                            ring: accent.accent,
                          ),
                        )
                      : TweenAnimationBuilder<Rect?>(
                          tween: RectTween(end: hole),
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          builder: (context, rect, _) => CustomPaint(
                            painter: _ScrimPainter(
                              hole: rect,
                              scrim: scrim,
                              ring: accent.accent,
                            ),
                          ),
                        ),
                ),
              ),
              // 구멍 자리 표시(테스트가 잰다). 누르면 막과 같이 다음으로 넘어간다.
              if (hole != null)
                Positioned.fromRect(
                  rect: hole,
                  child: const IgnorePointer(
                    child: SizedBox.expand(key: ValueKey('coach-hole')),
                  ),
                ),
              if (hole != null)
                _CardSlot(
                  hole: hole,
                  area: size,
                  child: _CoachCard(
                    key: ValueKey(_index),
                    step: _step,
                    index: _index,
                    total: widget.steps.length,
                    last: _last,
                    onNext: _next,
                    onPrev: _index > 0 ? _prev : null,
                    onSkip: _close,
                    l: l,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 카드 자리 — 구멍이 화면 아래쪽이면 구멍 위에, 위쪽이면 아래에. 구멍 가운데를 가리키는
/// 작은 꼬리를 단다.
class _CardSlot extends StatelessWidget {
  const _CardSlot({
    required this.hole,
    required this.area,
    required this.child,
  });

  final Rect hole;
  final Size area;
  final Widget child;

  static const double _gap = 12;
  static const double _tail = 9;

  @override
  Widget build(BuildContext context) {
    final above = hole.center.dy > area.height / 2;
    final color = Theme.of(context).colorScheme.surface;
    final tailX = hole.center.dx.clamp(28.0, math.max(28.0, area.width - 28));
    final card = Align(
      alignment: above ? Alignment.bottomCenter : Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: child,
      ),
    );
    return Stack(
      children: [
        Positioned(
          left: 16,
          right: 16,
          top: above ? 16 : hole.bottom + _gap + _tail,
          bottom: above ? area.height - hole.top + _gap + _tail : 16,
          child: card,
        ),
        Positioned(
          left: tailX - _tail,
          top: above ? hole.top - _gap - _tail - 1 : hole.bottom + _gap + 1,
          child: CustomPaint(
            size: const Size(_tail * 2, _tail + 1),
            painter: _TailPainter(color: color, down: above),
          ),
        ),
      ],
    );
  }
}

class _CoachCard extends StatelessWidget {
  const _CoachCard({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.last,
    required this.onNext,
    required this.onPrev,
    required this.onSkip,
    required this.l,
  });

  final CoachStep step;
  final int index;
  final int total;
  final bool last;
  final VoidCallback onNext;
  final VoidCallback? onPrev;
  final VoidCallback onSkip;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final accent = AccentColors.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: step.title,
      child: Material(
        color: scheme.surface,
        elevation: 6,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    l.coachStepOf(index + 1, total),
                    style: AppType.size(tt.labelMedium).copyWith(
                      color: accent.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (!last)
                    TextButton(onPressed: onSkip, child: Text(l.coachSkip)),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(step.icon, size: 20, color: accent.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        keepAll(step.title),
                        style: AppType.size(
                          tt.titleMedium,
                        ).copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                keepAll(step.body),
                style: AppType.size(
                  tt.bodyMedium,
                ).copyWith(color: scheme.onSurfaceVariant, height: 1.5),
              ),
              if (step.examples.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in step.examples)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          '"$e"',
                          style: AppType.size(
                            tt.bodySmall,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  if (onPrev != null)
                    TextButton(onPressed: onPrev, child: Text(l.coachPrev)),
                  const Spacer(),
                  FilledButton(
                    onPressed: onNext,
                    child: Text(last ? l.coachDone : l.coachNext),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter({required this.hole, required this.scrim, required this.ring});

  final Rect? hole;
  final Color scrim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    final h = hole;
    RRect? r;
    if (h != null) {
      r = RRect.fromRectAndRadius(
        h,
        Radius.circular(math.min(h.shortestSide / 2, 30)),
      );
      path.addRRect(r);
    }
    canvas.drawPath(path, Paint()..color = scrim);
    if (r != null) {
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ring,
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter old) =>
      old.hole != hole || old.scrim != scrim || old.ring != ring;
}

class _TailPainter extends CustomPainter {
  _TailPainter({required this.color, required this.down});

  final Color color;
  final bool down;

  @override
  void paint(Canvas canvas, Size size) {
    final path = down
        ? (Path()
            ..moveTo(0, 0)
            ..lineTo(size.width, 0)
            ..lineTo(size.width / 2, size.height)
            ..close())
        : (Path()
            ..moveTo(0, size.height)
            ..lineTo(size.width, size.height)
            ..lineTo(size.width / 2, 0)
            ..close());
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter old) =>
      old.color != color || old.down != down;
}

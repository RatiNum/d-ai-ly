import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/demo_flags.dart';
import 'core/launch/app_actions.dart';
import 'core/launch/quick_shortcuts.dart';
import 'core/launch/widget_launch.dart';
import 'core/services/app_lock_service.dart';
import 'core/services/desktop_window.dart';
import 'core/services/notification_actions.dart';
import 'core/services/notification_service.dart';
import 'l10n/app_localizations.dart';
import 'core/theme/app_lines.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_tokens.dart';
import 'features/nudge/data/morning_brief.dart';
import 'features/nudge/data/nudge_runner.dart';
import 'features/calendar/data/calendar_repository.dart';
import 'features/calendar/widgets/event_form.dart';
import 'features/goals/widgets/goal_detail_sheet.dart';
import 'features/recurrence/recurrence_service.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/goals/presentation/goals_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/expenses/presentation/expenses_screen.dart';
import 'features/input/widgets/bottom_input_bar.dart';
import 'features/onboarding/coach/coach_steps.dart';
import 'features/onboarding/coach/coach_tour.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/onboarding/presentation/usage_guide_screen.dart';
import 'features/payments/payment_capture_flow.dart';
import 'features/search/presentation/search_screen.dart';
import 'features/share/share_receiver.dart';
import 'features/share/shared_image.dart';
import 'features/suggestions/clipboard_offer.dart';
import 'features/exhibit/widgets/exhibit_log_widgets.dart';
import 'features/usability/widgets/usability_layer.dart';
import 'features/usertest/usertest_controller.dart'
    show kUserTestBuild, kUserTestTasks;
import 'features/usertest/widgets/usertest_layer.dart';
import 'providers/clock_provider.dart';
import 'providers/goals_provider.dart';
import 'providers/home_refresh.dart';
import 'providers/nudge_provider.dart';
import 'providers/settings_provider.dart';
import 'shared/app_snack.dart';
import 'shared/keep_all.dart';
import 'shared/widgets/demo_stage.dart';
import 'shared/widgets/web_column.dart';
import 'app_restart.dart';
import 'features/quick/quick_entry.dart';
import 'shared/quick/quick_kind_bar.dart';

class DailyApp extends ConsumerWidget {
  const DailyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeChoice = ref.watch(themeControllerProvider);
    // 시간 자동이면 07:00·19:00 경계와 앱 복귀 때 다시 고른다(켜 둔 채로도 바뀐다).
    final night = themeChoice == ThemeChoice.auto
        ? ref.watch(isNightProvider)
        : null;
    final palette = ref.watch(paletteControllerProvider);
    final language = ref.watch(languageControllerProvider);
    final onboarded = ref.watch(onboardedProvider);

    return MaterialApp(
      title: 'D-AI-LY',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: resolveLocale(language),
      theme: AppTheme.light(palette: palette),
      darkTheme: AppTheme.dark(palette: palette),
      themeMode: resolveThemeMode(themeChoice, night: night),
      // 잠금 게이트는 루트 내비게이터 **위**에 둔다. home 자리에 두면 잠가도 그 위로
      // 쌓인 화면·시트(설정·백업 내보내기 등)가 그대로 보이고 눌린다.
      // 사용성 측정 층(탭 세기·측정 패널)은 잠금 덮개 아래, 내비게이터 위에 둔다.
      // 전시 기록 표시도 같은 자리 — 켜져 있으면 화면 위에 '기록 중'을 띄운다.
      builder: (context, child) {
        final app = AppLockGate(
          child: ExhibitLayer(
            child: UsabilityLayer(child: child ?? const SizedBox.shrink()),
          ),
        );
        // 과제를 켠 웹 사용자 테스트 빌드만 앱 전체를 동의·과제·설문 층으로 감싼다.
        // 넓은 브라우저에서는 휴대폰 폭 기둥 하나로 가운데 세운다(웹만).
        return WebColumn(
          enabled: kIsWeb,
          child: kUserTestBuild && kUserTestTasks
              ? UserTestLayer(child: app)
              : app,
        );
      },
      home: onboarded.when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => const MainScreen(),
        // 웹 사용자 테스트(과제 없음)는 처음에 자세한 사용 설명서를 온보딩으로 보여 준다.
        data: (done) => done
            ? const MainScreen()
            : kUserTestBuild && !kUserTestTasks
            ? const UsageGuideScreen(asOnboarding: true)
            : const OnboardingScreen(),
      ),
    );
  }
}

/// 앱 잠금 게이트 — 잠금이 켜져 있으면 시작할 때와, 백그라운드에 [relockAfter]
/// 이상 머물다 돌아왔을 때 인증 화면으로 앱 전체를 덮는다.
///
/// MaterialApp.builder 에서 내비게이터를 감싸므로, 그 위에 쌓인 화면·시트·대화상자도
/// 함께 덮인다. 앱은 덮개 아래에 그대로 살려 두고(입력 중인 흐름·화면 상태 유지),
/// 잠긴 동안에는 포인터·키보드 포커스·스크린리더·애니메이션에서 빼낸다.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.child,
    @visibleForTesting this.service,
    @visibleForTesting this.now,
  });

  final Widget child;

  /// 테스트에서 설정·인증을 바꿔 끼운다(기본 [AppLockService]).
  final AppLockService? service;

  /// 테스트용 시계(기본 [DateTime.now]).
  final DateTime Function()? now;

  /// 재잠금 유예. 60초: 앱 전환·알림 확인 같은 순간 이탈까지 매번 인증을
  /// 요구하면 체감 마찰이 커서 통과시키되, 자리를 비운 사이 타인이 기기를
  /// 집어 드는 시나리오(분 단위)는 막는 절충값.
  static const relockAfter = Duration(seconds: 60);

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late final AppLockService _service = widget.service ?? AppLockService();

  bool? _locked; // null=설정 로딩 중, true=잠김, false=통과
  bool _authInFlight = false; // 자동 시도와 버튼 재시도의 프롬프트 중복 방지
  DateTime? _awaySince; // 실제로 화면에서 사라진(hidden·paused) 시각

  /// 덮개 아래 앱의 초점 범위 — 덮개를 걷으면 키보드 초점을 여기로 돌려준다.
  final _content = FocusScopeNode(debugLabel: 'app content');

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 잠금을 못 쓰는 플랫폼은 로딩 덮개 없이 바로 통과.
    if (!_service.isSupported) _locked = false;
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _content.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final enabled = _service.isSupported && await _service.isEnabled();
    if (!mounted) return;
    // 잠금이 켜져 있으면 스크린샷·최근 앱 미리보기 노출도 함께 차단.
    _service.setSecureFlag(enabled);
    if (enabled) _clearSnacks();
    setState(() => _locked = enabled);
    if (enabled) {
      // 첫 프레임 뒤에 자동으로 1회 인증 — 실패해도 버튼으로 재시도 가능.
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
    } else {
      _returnFocus();
    }
  }

  /// 덮개가 걷히면 키보드 초점을 앱으로 돌려준다. 덮개에 있던 초점이 사라지면 단축키
  /// ·Tab 이동이 닿을 곳이 없다(macOS 는 무엇이든 누르기 전까지 키가 먹지 않았다).
  void _returnFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _locked == false && !_content.hasFocus) {
      _content.requestFocus();
    }
  });

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 인증 프롬프트가 뜨면 앱이 inactive 로 빠지므로 inactive 는 무시하고, 화면에서
    // 실제로 사라진 시각만 기록한다. macOS 는 창을 숨기거나 내려도 paused 가 오지
    // 않고 hidden 에서 멈추므로 hidden 도 이탈로 본다(모바일은 hidden → paused 순).
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _awaySince ??= _now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final awaySince = _awaySince;
    _awaySince = null;
    if (awaySince == null) return;
    _onResumed(_now().difference(awaySince));
  }

  Future<void> _onResumed(Duration away) async {
    // 세션 중 설정이 바뀌었을 수 있어 복귀 시점 값을 다시 읽는다.
    final enabled = _service.isSupported && await _service.isEnabled();
    if (!mounted) return;
    // 액티비티 재생성 등으로 FLAG_SECURE 가 풀렸을 수 있어 복귀마다 재동기화.
    _service.setSecureFlag(enabled);
    if (!enabled || away < AppLockGate.relockAfter) return;
    if (_locked == true) return; // 이미 잠김(인증 대기 중) — 프롬프트 중복 방지
    _clearSnacks();
    setState(() => _locked = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
  }

  /// 잠그기 전에 떠 있는 스낵바를 걷는다 — 결과 문장(저장한 일정·금액)과 되돌리기
  /// 버튼이 잠금 해제 뒤까지 남지 않게(스크린리더 사용자의 버튼 스낵바는 저절로
  /// 닫히지도 않는다).
  void _clearSnacks() => ScaffoldMessenger.maybeOf(context)?.clearSnackBars();

  Future<void> _tryUnlock() async {
    if (_authInFlight || _locked != true || !mounted) return;
    _authInFlight = true;
    try {
      final reason = AppLocalizations.of(context)!.appLockReason;
      final ok = await _service.authenticate(reason);
      if (ok && mounted) {
        setState(() => _locked = false);
        _returnFocus();
      }
    } finally {
      _authInFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final covered = _locked != false;
    // 자식 트리 모양을 잠금과 무관하게 고정한다 — 바뀌면 아래 앱 상태가 통째로 버려진다.
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: covered,
          child: ExcludeFocus(
            // 하드웨어 키보드 입력이 덮개 아래 입력바로 새지 않게(macOS).
            excluding: covered,
            child: FocusScope(
              node: _content,
              child: ExcludeSemantics(
                excluding: covered,
                child: TickerMode(enabled: !covered, child: widget.child),
              ),
            ),
          ),
        ),
        if (covered)
          _LockScreen(loading: _locked == null, onUnlock: _tryUnlock),
      ],
    );
  }
}

/// 잠금 덮개. 내비게이터 바깥이라 툴팁·오버레이를 쓰지 않고, 스낵바가 덮개에
/// 뜨지 않도록 자기 메신저를 따로 둔다.
class _LockScreen extends StatefulWidget {
  const _LockScreen({required this.loading, required this.onUnlock});

  final bool loading;
  final VoidCallback onUnlock;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  final _unlockFocus = FocusNode(debugLabel: 'app lock unlock');

  @override
  void didUpdateWidget(_LockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading && !widget.loading) _focusUnlock();
  }

  @override
  void initState() {
    super.initState();
    if (!widget.loading) _focusUnlock();
  }

  /// 키보드만으로도 바로 풀 수 있게(Space·Enter) 해제 버튼에 포커스를 준다.
  void _focusUnlock() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _unlockFocus.requestFocus();
  });

  @override
  void dispose() {
    _unlockFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) {
      return const ScaffoldMessenger(
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return ScaffoldMessenger(
      child: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.offline_bolt,
                  size: 48,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'D-AI-LY',
                style: AppType.size(Theme.of(context).textTheme.titleMedium)
                    .copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: scheme.primary,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                keepAll(l.appLockLockedMsg),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                focusNode: _unlockFocus,
                onPressed: widget.onUnlock,
                icon: const Icon(Icons.lock_open_rounded, size: 18),
                label: Text(l.appLockUnlockBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

/// 시작 작업(알림 초기화·정기 생성·넛지 점검)을 한 번만 돌리고, 셸을 띄운다.
///
/// 시연 빌드(DEMO_STAGE)는 셸 네 개를 한 창에 가로로 놓는다 — 각 칸이 탭바와
/// 입력바를 그대로 가진 완전한 앱이라, 어느 칸에서든 같은 기능을 쓸 수 있고
/// 한 칸의 입력이 다른 칸에 즉시 나타난다(같은 provider). 시작 작업은 칸이 아니라
/// 여기서 한 번만 한다 — 셸마다 돌리면 정기 생성·넛지가 네 번 시도된다.
class _MainScreenState extends ConsumerState<MainScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // 다시 앞으로 오면 '오늘'과 시간 자동 테마를 지금 시각에 맞춘다 — 잠든 사이에는
    // 자정·07:00·19:00 타이머가 제때 울리지 않는다.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        ref.read(currentDayProvider.notifier).refresh();
        ref.read(isNightProvider.notifier).refresh();
        // 잠든 사이 알림 버튼으로 답하거나 할 일을 바꿨으면 화면에 반영하고, 다음
        // 아침 브리핑을 지금 데이터로 다시 건다.
        NotificationActions.drainQueued();
        scheduleDailyBriefs();
        // 자리를 비운 사이 쌓인 결제 알림을 지출로 적는다(Android 에서 켰을 때만).
        drainPaymentsInForeground(context);
        _takeShared();
      },
    );
    // 알림 초기화 + 권한 요청(화면이 뜬 포그라운드에서만 묻는다) + 정기 일정/수입 생성
    // + 일일 넛지 점검(오프라인/실패는 내부에서 무시).
    NotificationService.requestPermissions();
    // 알림 버튼으로 켜졌으면 그 동작을, 꺼진 사이 받은 답장·바뀐 할 일을 화면에 넘긴다.
    NotificationService.consumeLaunchAction();
    NotificationActions.drainQueued();
    // 꺼져 있던 사이 쌓인 결제 알림도 — 결과를 스낵바로 알리므로 첫 프레임 뒤에.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) drainPaymentsInForeground(context);
    });
    // 홈 위젯의 간편 입력 버튼 — 버튼으로 켜졌으면 그 분류의 금액 단계를 연다.
    WidgetLaunch.install();
    // 다른 앱의 '공유'로 켜졌으면 받은 글·사진을 넘긴다(돌아올 때도 본다).
    _takeShared();
    // 시작 작업이 DB 를 바꾸므로, 끝난 뒤 이미 렌더된 대시보드 프로바이더를 갱신한다.
    RecurrenceService().run().then((_) async {
      // 알람 일정 알림 재예약(재설치·백업 복원·기기 재부팅 뒤에도 살아나게).
      await CalendarRepository().resyncReminders();
      // 정기 일정이 만들어진 뒤에 아침 브리핑을 걸어야 그날 일정 수가 맞는다.
      await scheduleDailyBriefs();
      if (!mounted) return;
      invalidateCalendarRelated(ref);
      invalidateTaskRelated(ref); // 정기 수입 → 저축 배분으로 목표도 변할 수 있음
      invalidateMoneyRelated(ref); // 정기 생성분(이번 달)도 가계부·위젯에 반영
    });
    NudgeRunner().runDaily().then((_) {
      if (!mounted) return;
      ref.invalidate(nudgeLogProvider);
      ref.invalidate(unreadNudgeCountProvider);
    });
    // 시연 레이아웃은 네 칸 폭의 창이 필요하다(macOS 만 네이티브 채널, 나머지 no-op).
    if (demoStage) {
      DesktopWindow.resize(width: demoWindowWidth, height: demoWindowHeight);
    } // 기기 기록 삭제·백업 복원으로 앱을 다시 만든 경우 그 결과를 알린다.
    final notice = AppRestart.takeNotice();
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger != null) showAppSnack(messenger, notice);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 앱 아이콘 바로가기(지출 기록·일정 추가·검색) — 바로가기로 켜졌으면 그 동작도 넘긴다.
    // 제목은 화면 언어를 따른다(설정에서 언어를 바꾸면 여기로 다시 온다).
    QuickShortcuts.install(AppLocalizations.of(context)!);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// 다른 앱에서 공유받은 글은 입력창 위에서 넣을지 묻고, 사진은 셸이 무엇으로 읽을지
  /// 묻는다(시연 레이아웃에서도 한 번만 — 셸마다 꺼내지 않는다).
  void _takeShared() =>
      ShareReceiver.poll(ref.read(clipboardOfferProvider.notifier));

  @override
  Widget build(BuildContext context) {
    if (demoStage) {
      return DemoStage(
        panes: [
          for (var i = 0; i < AppShell.tabCount; i++) AppShell(initialIndex: i),
        ],
      );
    }
    return const AppShell();
  }
}

/// 4탭 + 하단 탭바 + 단일 입력바 — 앱의 화면 셸.
///
/// [initialIndex] 로 시작 탭을 정한다. 일반 빌드는 홈, 시연 레이아웃은 칸마다 다른
/// 탭으로 시작하되 탭바는 살아 있어 어느 칸에서든 옮겨 다닐 수 있다.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    this.initialIndex = 0,
    @visibleForTesting this.screens,
  });

  final int initialIndex;

  /// 테스트에서 탭 화면을 바꿔 끼운다(기본 홈·목표·캘린더·가계부).
  final List<Widget>? screens;

  static const tabCount = 4;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin {
  late int _currentIndex = widget.initialIndex.clamp(0, AppShell.tabCount - 1);

  // 탭 전환 페이드-스루. AnimatedSwitcher 는 element 재생성으로 각 탭 state 를
  // 잃기 때문에, IndexedStack 을 유지한 채 컨트롤러만 재트리거하는 방식을 쓴다.
  late final AnimationController _tabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final CurvedAnimation _tabCurve = CurvedAnimation(
    parent: _tabAnim,
    curve: Curves.easeOutCubic,
  );

  /// 화면 짚어 주기가 밝힐 입력바 자리(셸마다 따로 — 시연 레이아웃은 셸이 넷이다).
  final _coach = CoachTargets();
  bool _touring = false;

  @override
  void initState() {
    super.initState();
    // 첫 프레임 뒤에 받는다 — 앱이 알림으로 켜져 동작이 먼저 와 있어도 시트·탭 전환이
    // 빌드 중에 일어나지 않게.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppActionBus.instance.addHandler(_onAppAction);
      _maybeTour(_tabs[_currentIndex]);
    });
  }

  /// 탭에 처음 들어오면 그 탭의 입력바 기능을 짚어 준다(한 번만, [force] 면 다시).
  /// 시트나 다른 화면이 위에 떠 있으면 이번에는 넘어간다 — 다음에 그 탭에 올 때 한다.
  Future<void> _maybeTour(String tab, {bool force = false}) async {
    if (!coachTourEnabled() || _touring) return;
    _touring = true;
    try {
      final store = CoachTourStore();
      if (!force && await store.seen(tab)) return;
      // 탭 전환 페이드와 입력바 배치가 끝난 뒤에 잰다.
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted || _tabs[_currentIndex] != tab) return;
      var steps = coachStepsFor(tab, _coach, AppLocalizations.of(context)!);
      // 탭 화면이 아직 데이터를 불러오는 중이면 짚을 카드(요약·레벨·보기 버튼)가 늦게
      // 그려진다(웹은 첫 DB 읽기가 느리다) — 그 카드들이 생길 때까지 잠깐(최대 3초) 기다린다.
      for (
        var i = 0;
        i < 15 && steps.any((s) => _coach.isAnchor(s.target) && !s.visible);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (!mounted || _tabs[_currentIndex] != tab) return;
      }
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      steps = coachStepsFor(tab, _coach, AppLocalizations.of(context)!);
      // 입력바 위쪽 끝부터 화면 아래까지가 탭 화면을 가리는 독이다.
      final bar = _coach.bar.currentContext?.findRenderObject();
      final dock = bar is RenderBox && bar.hasSize
          ? MediaQuery.sizeOf(context).height -
                bar.localToGlobal(Offset.zero).dy +
                8
          : 0.0;
      await showCoachTour(context, steps, dockHeight: dock);
      await store.markSeen(tab);
    } finally {
      _touring = false;
    }
  }

  @override
  void dispose() {
    AppActionBus.instance.removeHandler(_onAppAction);
    _tabCurve.dispose();
    _tabAnim.dispose();
    super.dispose();
  }

  /// 앱 밖(알림 버튼·바로가기)에서 온 동작. 문장 보내기는 입력바가 받는다.
  bool _onAppAction(AppAction action) {
    if (!mounted) return false;
    switch (action) {
      case OpenTab(:final index):
        _selectTab(index.clamp(0, AppShell.tabCount - 1));
      case OpenQuickMoney(:final kind, :final category):
        openQuickEntry(
          context,
          kind == 'income' ? QuickEntryKind.income : QuickEntryKind.expense,
          initialCategory: category,
        );
      case OpenEventForm():
        EventFormSheet.show(context);
      case OpenQuickEvent():
        openQuickEntry(context, QuickEntryKind.event);
      case OpenSearch():
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
      case ReadSharedImage(:final path):
        // 고른 쪽 탭으로 옮긴 뒤 읽는다 — 저장한 지출·일정이 바로 보이게.
        readSharedImage(
          context,
          ref,
          path,
          onChoice: (choice) {
            if (choice == SharedImageChoice.receipt) {
              _selectTab(OpenTab.expenses.index);
            } else if (choice == SharedImageChoice.schedule) {
              _selectTab(OpenTab.calendar.index);
            }
            // 대화에서는 일정과 지출이 함께 나온다 — 탭은 그대로 둔다.
          },
        );
      case OpenGoal(:final id):
        _openGoal(id);
      case RefreshTasks():
        invalidateTaskRelated(ref);
      case SubmitText():
        return false;
    }
    return true;
  }

  Future<void> _openGoal(int id) async {
    final goal = await ref.read(goalsRepositoryProvider).getGoal(id);
    if (goal == null || !mounted) return;
    await GoalDetailSheet.show(context, goal);
  }

  static const _screens = [
    HomeScreen(),
    GoalsScreen(),
    CalendarScreen(),
    ExpensesScreen(),
  ];
  static const _tabs = ['home', 'goals', 'calendar', 'expenses'];

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    _tabAnim.forward(from: 0);
    _maybeTour(_tabs[index]);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tab = _tabs[_currentIndex];
    // 입력바를 본문 위 레이어가 아니라 하단 독(입력바 + 탭바)에 둔다. Scaffold 는
    // 스낵바를 하단 위젯 **위에** 올리므로, 결과 스낵바가 입력창을 가리지 않는다
    // (본문 레이어에 두면 스낵바가 그 위에 겹친다 — 리허설에서 지적된 불편).
    // extendBody 로 본문이 독 뒤까지 이어져 입력바의 블러가 여전히 내용을 비춘다.
    final scaffold = Scaffold(
      extendBody: true,
      body: FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_tabCurve),
        child: ScaleTransition(
          scale: Tween(begin: 0.99, end: 1.0).animate(_tabCurve),
          child: IndexedStack(
            index: _currentIndex,
            children: widget.screens ?? _screens,
          ),
        ),
      ),
      bottomNavigationBar: _BottomDock(
        inputBar: BottomInputBar(contextTab: tab, coachTargets: _coach),
        navigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: _selectTab,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: l.navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.flag_outlined),
              selectedIcon: const Icon(Icons.flag),
              label: l.navGoals,
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: l.navCalendar,
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: const Icon(Icons.account_balance_wallet),
              label: l.navExpenses,
            ),
          ],
        ),
      ),
    );
    // 메뉴의 '사용법 다시 보기'가 지금 탭의 짚어 주기를 다시 띄운다. 탭 화면 안의 짚을
    // 자리(CoachAnchor)는 셸의 _coach 에 이름으로 걸린다.
    if (!coachTourEnabled()) return scaffold;
    return CoachTargetsScope(
      targets: _coach,
      child: CoachTourScope(
        replay: () => _maybeTour(tab, force: true),
        child: scaffold,
      ),
    );
  }
}

/// 하단 독 — 입력바 위, 탭바 아래. 키보드가 올라오면 독 전체를 키보드 위로 올리고
/// 탭바는 숨긴다(입력 중에는 탭 이동보다 입력창이 보이는 것이 먼저다).
class _BottomDock extends StatelessWidget {
  const _BottomDock({required this.inputBar, required this.navigationBar});

  final Widget inputBar;
  final Widget navigationBar;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          inputBar,
          // 탭바 위 1pt 선 — 본문과 탭바의 경계(머리줄 아래 선과 같은 색, 11-26).
          if (keyboard == 0)
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppLines.strong(scheme))),
              ),
              child: navigationBar,
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/demo_flags.dart';
import 'core/services/app_lock_service.dart';
import 'core/services/desktop_window.dart';
import 'core/services/notification_service.dart';
import 'l10n/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_tokens.dart';
import 'features/nudge/data/nudge_runner.dart';
import 'features/calendar/data/calendar_repository.dart';
import 'features/recurrence/recurrence_service.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/goals/presentation/goals_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/expenses/presentation/expenses_screen.dart';
import 'features/input/widgets/bottom_input_bar.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'providers/home_refresh.dart';
import 'providers/nudge_provider.dart';
import 'providers/settings_provider.dart';
import 'shared/app_snack.dart';
import 'shared/keep_all.dart';
import 'shared/widgets/demo_stage.dart';
import 'app_restart.dart';

class DailyApp extends ConsumerWidget {
  const DailyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeChoice = ref.watch(themeControllerProvider);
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
      themeMode: resolveThemeMode(themeChoice),
      home: _AppLockGate(
        child: onboarded.when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => const MainScreen(),
          data: (done) => done ? const MainScreen() : const OnboardingScreen(),
        ),
      ),
    );
  }
}

/// 앱 시작 시 잠금 게이트 — 설정이 켜진 모바일에서만 인증 화면을 먼저 보여준다.
/// 백그라운드에 [_relockAfter] 이상 머물다 복귀하면 다시 잠근다(resume 재잠금).
class _AppLockGate extends StatefulWidget {
  final Widget child;
  const _AppLockGate({required this.child});

  @override
  State<_AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<_AppLockGate>
    with WidgetsBindingObserver {
  /// 재잠금 유예. 60초: 앱 전환·알림 확인 같은 순간 이탈까지 매번 인증을
  /// 요구하면 체감 마찰이 커서 통과시키되, 자리를 비운 사이 타인이 기기를
  /// 집어 드는 시나리오(분 단위)는 막는 절충값.
  static const _relockAfter = Duration(seconds: 60);

  bool? _locked; // null=설정 로딩 중, true=잠김, false=통과
  bool _authInFlight = false; // 자동 시도와 버튼 재시도의 프롬프트 중복 방지
  DateTime? _pausedAt; // 실제 백그라운드(paused) 진입 시각

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _init() async {
    final enabled =
        AppLockService.supported && await AppLockService().isEnabled();
    if (!mounted) return;
    // 잠금이 켜져 있으면 스크린샷·최근 앱 미리보기 노출도 함께 차단.
    AppLockService().setSecureFlag(enabled);
    if (enabled) _clearSnacks();
    setState(() => _locked = enabled);
    if (enabled) {
      // 첫 프레임 뒤에 자동으로 1회 인증 — 실패해도 버튼으로 재시도 가능.
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // stickyAuth 인증 프롬프트가 뜨면 앱이 inactive 로 빠지므로, inactive 는
    // 무시하고 실제 백그라운드 진입(paused) 시각만 기록해 프롬프트 도중
    // 전환이 재잠금을 유발하지 않게 한다.
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (pausedAt == null) return;
    _onResumed(DateTime.now().difference(pausedAt));
  }

  Future<void> _onResumed(Duration away) async {
    // 세션 중 설정이 바뀌었을 수 있어 복귀 시점 값을 다시 읽는다.
    final enabled =
        AppLockService.supported && await AppLockService().isEnabled();
    if (!mounted) return;
    // 액티비티 재생성 등으로 FLAG_SECURE 가 풀렸을 수 있어 복귀마다 재동기화.
    AppLockService().setSecureFlag(enabled);
    if (!enabled || away < _relockAfter) return;
    if (_locked == true) return; // 이미 잠김(인증 대기 중) — 프롬프트 중복 방지
    _clearSnacks();
    setState(() => _locked = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
  }

  /// 잠그기 전에 떠 있는 스낵바를 걷는다. 메신저는 잠금 화면보다 위에 있어 그대로 두면
  /// 결과 문장(저장한 일정·금액)과 되돌리기 버튼이 잠금 화면에 넘어온다 — 스크린리더
  /// 사용자의 버튼 스낵바는 저절로 닫히지도 않는다.
  void _clearSnacks() => ScaffoldMessenger.maybeOf(context)?.clearSnackBars();

  Future<void> _tryUnlock() async {
    if (_authInFlight || _locked != true || !mounted) return;
    _authInFlight = true;
    try {
      final reason = AppLocalizations.of(context)!.appLockReason;
      final ok = await AppLockService().authenticate(reason);
      if (ok && mounted) setState(() => _locked = false);
    } finally {
      _authInFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_locked == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_locked == false) return widget.child;

    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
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
              child: Icon(Icons.offline_bolt, size: 48, color: scheme.primary),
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
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _tryUnlock,
              icon: const Icon(Icons.lock_open_rounded, size: 18),
              label: Text(l.appLockUnlockBtn),
            ),
          ],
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
  @override
  void initState() {
    super.initState();
    // 알림 초기화 + 정기 일정/수입 생성 + 일일 넛지 점검(오프라인/실패는 내부에서 무시).
    NotificationService.init();
    // 시작 작업이 DB 를 바꾸므로, 끝난 뒤 이미 렌더된 대시보드 프로바이더를 갱신한다.
    RecurrenceService().run().then((_) async {
      // 알람 일정 알림 재예약(재설치·백업 복원·기기 재부팅 뒤에도 살아나게).
      await CalendarRepository().resyncReminders();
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
  const AppShell({super.key, this.initialIndex = 0});

  final int initialIndex;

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

  @override
  void dispose() {
    _tabCurve.dispose();
    _tabAnim.dispose();
    super.dispose();
  }

  static const _screens = [
    HomeScreen(),
    GoalsScreen(),
    CalendarScreen(),
    ExpensesScreen(),
  ];
  static const _tabs = ['home', 'goals', 'calendar', 'expenses'];

  @override
  Widget build(BuildContext context) {
    // 입력바를 본문 위 레이어가 아니라 하단 독(입력바 + 탭바)에 둔다. Scaffold 는
    // 스낵바를 하단 위젯 **위에** 올리므로, 결과 스낵바가 입력창을 가리지 않는다
    // (본문 레이어에 두면 스낵바가 그 위에 겹친다 — 리허설에서 지적된 불편).
    // extendBody 로 본문이 독 뒤까지 이어져 입력바의 블러가 여전히 내용을 비춘다.
    return Scaffold(
      extendBody: true,
      body: FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_tabCurve),
        child: ScaleTransition(
          scale: Tween(begin: 0.99, end: 1.0).animate(_tabCurve),
          child: IndexedStack(index: _currentIndex, children: _screens),
        ),
      ),
      bottomNavigationBar: _BottomDock(
        inputBar: BottomInputBar(contextTab: _tabs[_currentIndex]),
        navigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) {
            if (index == _currentIndex) return;
            setState(() => _currentIndex = index);
            _tabAnim.forward(from: 0);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: AppLocalizations.of(context)!.navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.flag_outlined),
              selectedIcon: const Icon(Icons.flag),
              label: AppLocalizations.of(context)!.navGoals,
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: AppLocalizations.of(context)!.navCalendar,
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: const Icon(Icons.account_balance_wallet),
              label: AppLocalizations.of(context)!.navExpenses,
            ),
          ],
        ),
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
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [inputBar, if (keyboard == 0) navigationBar],
      ),
    );
  }
}

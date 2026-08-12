import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/services/app_lock_service.dart';
import 'core/services/notification_service.dart';
import 'l10n/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'features/nudge/data/nudge_runner.dart';
import 'features/recurrence/recurrence_service.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/goals/presentation/goals_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/expenses/presentation/expenses_screen.dart';
import 'features/input/widgets/bottom_input_bar.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'providers/expenses_provider.dart';
import 'providers/home_refresh.dart';
import 'providers/nudge_provider.dart';
import 'providers/settings_provider.dart';

class DailyApp extends ConsumerWidget {
  const DailyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeChoice = ref.watch(themeControllerProvider);
    final language = ref.watch(languageControllerProvider);
    final onboarded = ref.watch(onboardedProvider);

    return MaterialApp(
      title: 'D-AI-LY',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: resolveLocale(language),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: resolveThemeMode(themeChoice),
      home: _AppLockGate(
        child: onboarded.when(
          loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => const MainScreen(),
          data: (done) => done ? const MainScreen() : const OnboardingScreen(),
        ),
      ),
    );
  }
}

/// 앱 시작 시 잠금 게이트 — 설정이 켜진 모바일에서만 인증 화면을 먼저 보여준다.
/// resume 재잠금은 범위 밖(시작 시 1회만 검사).
class _AppLockGate extends StatefulWidget {
  final Widget child;
  const _AppLockGate({required this.child});

  @override
  State<_AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<_AppLockGate> {
  bool? _locked; // null=설정 로딩 중, true=잠김, false=통과
  bool _authInFlight = false; // 자동 시도와 버튼 재시도의 프롬프트 중복 방지

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final enabled =
        AppLockService.supported && await AppLockService().isEnabled();
    if (!mounted) return;
    setState(() => _locked = enabled);
    if (enabled) {
      // 첫 프레임 뒤에 자동으로 1회 인증 — 실패해도 버튼으로 재시도 가능.
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
    }
  }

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
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.appLockLockedMsg,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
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

class _MainScreenState extends ConsumerState<MainScreen>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;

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
  void initState() {
    super.initState();
    // 알림 초기화 + 정기 일정/수입 생성 + 일일 넛지 점검(오프라인/실패는 내부에서 무시).
    NotificationService.init();
    // 시작 작업이 DB 를 바꾸므로, 끝난 뒤 이미 렌더된 대시보드 프로바이더를 갱신한다.
    RecurrenceService().run().then((_) {
      if (!mounted) return;
      invalidateCalendarRelated(ref);
      invalidateTaskRelated(ref); // 정기 수입 → 저축 배분으로 목표도 변할 수 있음
      final month = DateTime.now().toIso8601String().substring(0, 7);
      ref.invalidate(expensesProvider(month));
      ref.invalidate(incomesProvider(month));
    });
    NudgeRunner().runDaily().then((_) {
      if (!mounted) return;
      ref.invalidate(nudgeLogProvider);
      ref.invalidate(unreadNudgeCountProvider);
    });
  }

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
    return Scaffold(
      body: Stack(
        children: [
          // 입력바는 별도 레이어라 페이드 대상에서 제외 — IndexedStack 만 감싼다.
          FadeTransition(
            opacity: Tween(begin: 0.35, end: 1.0).animate(_tabCurve),
            child: ScaleTransition(
              scale: Tween(begin: 0.99, end: 1.0).animate(_tabCurve),
              child: IndexedStack(index: _currentIndex, children: _screens),
            ),
          ),
          Positioned(
            bottom: 8,
            left: 0,
            right: 0,
            child: BottomInputBar(contextTab: _tabs[_currentIndex]),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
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
              label: AppLocalizations.of(context)!.navHome),
          NavigationDestination(
              icon: const Icon(Icons.flag_outlined),
              selectedIcon: const Icon(Icons.flag),
              label: AppLocalizations.of(context)!.navGoals),
          NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: AppLocalizations.of(context)!.navCalendar),
          NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: const Icon(Icons.account_balance_wallet),
              label: AppLocalizations.of(context)!.navExpenses),
        ],
      ),
    );
  }
}

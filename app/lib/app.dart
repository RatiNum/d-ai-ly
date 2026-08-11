import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      home: onboarded.when(
        loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => const MainScreen(),
        data: (done) => done ? const MainScreen() : const OnboardingScreen(),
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

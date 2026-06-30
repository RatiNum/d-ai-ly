import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'features/nudge/data/nudge_runner.dart';
import 'features/recurrence/recurrence_service.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/goals/presentation/goals_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/expenses/presentation/expenses_screen.dart';
import 'features/input/widgets/bottom_input_bar.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'providers/settings_provider.dart';

class DailyApp extends ConsumerWidget {
  const DailyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeChoice = ref.watch(themeControllerProvider);
    final onboarded = ref.watch(onboardedProvider);

    return MaterialApp(
      title: 'D-AI-LY',
      debugShowCheckedModeBanner: false,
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

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    // 알림 초기화 + 정기 일정/수입 생성 + 일일 넛지 점검(오프라인/실패는 내부에서 무시).
    NotificationService.init();
    RecurrenceService().run();
    NudgeRunner().runDaily();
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
          IndexedStack(index: _currentIndex, children: _screens),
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
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: '홈'),
          NavigationDestination(
              icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: '목표'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: '캘린더'),
          NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: '가계부'),
        ],
      ),
    );
  }
}

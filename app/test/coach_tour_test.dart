// 화면 짚어 주기(11-26) — 탭에 처음 들어오면 화면을 어둡게 하고 입력바의 한 곳만 밝혀
// 무엇을 하고 어떻게 쓰는지 알린다. 탭마다 한 번, 메뉴에서 다시 본다.
import 'package:daily_app/app.dart';
import 'package:daily_app/core/launch/app_actions.dart';
import 'package:daily_app/core/platform/platform_caps.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/menu/widgets/app_menu.dart';
import 'package:daily_app/features/onboarding/coach/coach_tour.dart';
import 'package:daily_app/features/onboarding/presentation/usage_guide_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => {'success': true, 'message': '처리했어요.', 'functions_called': []};
}

class _Connected extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _Log extends InteractionRepository {
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      const [];
}

Widget _screen(String name) => Scaffold(
  appBar: AppBar(
    leadingWidth: AppMenuButton.leadingWidth,
    leading: const AppMenuButton(),
  ),
  body: Center(child: Text(name)),
);

Future<void> _pump(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Size size = const Size(390, 844),
  double textScale = 1,
  List<Widget>? screens,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiServiceProvider.overrideWithValue(_Api()),
        connectivityProvider.overrideWithValue(_Connected()),
        onDeviceLlmProvider.overrideWithValue(_NoModel()),
        interactionRepositoryProvider.overrideWithValue(_Log()),
        weeklyReportsProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: AppShell(
          screens:
              screens ??
              [
                _screen('홈 화면'),
                _screen('목표 화면'),
                _screen('캘린더 화면'),
                _screen('가계부 화면'),
              ],
        ),
      ),
    ),
  );
  await tester.pump();
  // 탭 전환 뒤 450ms, 탭 화면의 카드가 없으면 최대 3초 더 기다렸다가 잰다.
  await _wait(tester);
  await tester.pumpAndSettle();
}

/// 짚어 주기가 뜰 때까지 — 탭 전환 450ms + 카드 기다림(최대 3초). 화면이 사이사이 다시
/// 그려지게 잘게 나눠 흘린다(한 번에 4초를 넘기면 늦게 그려지는 카드가 끼어들 틈이 없다).
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Finder _title(String t) => find.text(keepAll(t));

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, '다음'));
  await tester.pumpAndSettle();
}

Rect _hole(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('coach-hole')));

Rect _button(WidgetTester tester, String tooltip) =>
    tester.getRect(find.byTooltip(tooltip));

void main() {
  setUp(() {
    debugCoachTourEnabled = true;
    PlatformCaps.debugOs = 'android';
  });

  tearDown(() {
    debugCoachTourEnabled = null;
    PlatformCaps.debugOs = null;
    AppActionBus.instance.debugReset();
  });

  testWidgets('홈에 처음 들어오면 입력창 → 붙여넣기 → + → 사진 → 마이크 순으로 밝혀 짚는다', (
    tester,
  ) async {
    await _pump(tester);
    expect(_title('한 문장으로 기록해요'), findsOneWidget);
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('"내일 오후 3시 치과"'), findsOneWidget);
    // 입력창 단계는 입력바 전체(+와 마이크를 품은 알약)를 밝힌다.
    final bar = _hole(tester);
    expect(bar.contains(_button(tester, '간편 입력').center), isTrue);
    expect(bar.contains(_button(tester, '음성 입력').center), isTrue);

    await _next(tester);
    expect(_title('다른 곳의 문장을 그대로 붙여 넣어도 돼요'), findsOneWidget);
    expect(find.textContaining(keepAll('카드 결제 문자')), findsOneWidget);

    await _next(tester);
    expect(_title('+ 빠른 입력'), findsOneWidget);
    final plus = _hole(tester);
    expect(plus.contains(_button(tester, '간편 입력').center), isTrue);
    expect(plus.width, lessThan(80), reason: '+ 하나만 밝힌다');

    await _next(tester);
    expect(_title('사진으로 기록'), findsOneWidget);
    expect(_hole(tester).contains(_button(tester, '사진으로 기록').center), isTrue);

    await _next(tester);
    expect(_title('말로 기록'), findsOneWidget);
    expect(_hole(tester).contains(_button(tester, '음성 입력').center), isTrue);
    expect(find.text('건너뛰기'), findsNothing, reason: '마지막 단계');

    await tester.tap(find.widgetWithText(FilledButton, '알겠어요'));
    await tester.pumpAndSettle();
    expect(find.byType(CoachOverlay), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('coach_tour_seen_v1_home'), isTrue);
  });

  testWidgets('어두운 막 어디를 눌러도 다음, [이전]으로 돌아간다', (tester) async {
    await _pump(tester);
    await tester.tapAt(const Offset(195, 80));
    await tester.pumpAndSettle();
    expect(_title('다른 곳의 문장을 그대로 붙여 넣어도 돼요'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '이전'));
    await tester.pumpAndSettle();
    expect(_title('한 문장으로 기록해요'), findsOneWidget);
  });

  testWidgets('건너뛰어도 본 것으로 적어, 다시 열 때는 뜨지 않는다', (tester) async {
    await _pump(tester);
    await tester.tap(find.widgetWithText(TextButton, '건너뛰기'));
    await tester.pumpAndSettle();
    expect(find.byType(CoachOverlay), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('coach_tour_seen_v1_home'), isTrue);

    await _pump(tester, prefs: {'coach_tour_seen_v1_home': true});
    expect(find.byType(CoachOverlay), findsNothing);
  });

  testWidgets('다른 탭에 처음 가면 그 탭에서 달라지는 것만 짚는다', (tester) async {
    await _pump(tester, prefs: {'coach_tour_seen_v1_home': true});
    await tester.tap(find.text('가계부'));
    await tester.pump();
    await _wait(tester);
    await tester.pumpAndSettle();
    expect(_title('누르기만 하는 가계부'), findsOneWidget);
    // 사용자 테스트에서 어색하다던 안내를 고친 문구(11-30).
    expect(find.textContaining(keepAll('+를 눌러 지출을 기록할 수 있어요')), findsOneWidget);
    expect(find.textContaining('수입은 위쪽 칩'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    await _next(tester);
    expect(_title('영수증 사진'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '알겠어요'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('목표'));
    await tester.pump();
    await _wait(tester);
    await tester.pumpAndSettle();
    expect(_title('목표도 한 문장으로'), findsOneWidget);
  });

  testWidgets('사진 버튼이 없는 기기에서는 사진 단계를 건너뛴다', (tester) async {
    PlatformCaps.debugOs = 'linux';
    await _pump(tester);
    expect(find.text('1 / 4'), findsOneWidget);
  });

  testWidgets('메뉴의 [사용법 다시 보기]가 지금 탭의 짚어 주기를 다시 띄운다', (tester) async {
    await _pump(tester, prefs: {'coach_tour_seen_v1_home': true});
    expect(find.byType(CoachOverlay), findsNothing);
    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('menu-guide')),
      findsNothing,
      reason: '글 설명서 대신',
    );
    await tester.tap(find.byKey(const Key('menu-tour')));
    await tester.pump();
    await _wait(tester);
    await tester.pumpAndSettle();
    expect(_title('한 문장으로 기록해요'), findsOneWidget);
  });

  testWidgets('꺼진 빌드에서는 뜨지 않고, 메뉴는 글 설명서를 연다', (tester) async {
    debugCoachTourEnabled = false;
    await _pump(tester);
    expect(find.byType(CoachOverlay), findsNothing);
    await tester.tap(find.byKey(AppMenuButton.buttonKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-tour')), findsNothing);
    expect(find.byKey(const Key('menu-guide')), findsOneWidget);
  });

  testWidgets('320dp·글자 200% 에서도 카드가 넘치지 않는다', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    for (var i = 0; i < 4; i++) {
      await tester.tapAt(const Offset(160, 40));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('첫 화면은 앱 소개 한 쪽 — 시작하면 온보딩을 마친다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const UsageGuideScreen(asOnboarding: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_title('D-AI-LY에 오신 걸 환영해요'), findsOneWidget);
    expect(_title('한 문장이면 기록 끝'), findsOneWidget);
    expect(_title('들어가면 입력창의 기능을 화면에서 하나씩 짚어 드릴게요.'), findsOneWidget);
    expect(find.text('다음'), findsNothing, reason: '한 쪽뿐');
    await tester.tap(find.widgetWithText(FilledButton, '시작하기'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().any((k) => prefs.get(k) == true), isTrue);
  });

  group('탭 화면 안의 자리도 짚는다', () {
    // 홈: 요약 카드는 맨 위, 레벨 카드는 한참 아래(입력바에 가려진 자리) — 짚을 때 굴려 올린다.
    Widget home() => Scaffold(
      body: ListView(
        children: const [
          CoachAnchor(
            id: 'home.hero',
            child: SizedBox(height: 140, child: Text('요약 카드')),
          ),
          SizedBox(height: 900),
          CoachAnchor(
            id: 'home.level',
            child: SizedBox(height: 120, child: Text('레벨 카드')),
          ),
          SizedBox(height: 600),
        ],
      ),
    );
    Widget calendar() => const Scaffold(
      body: Column(
        children: [
          CoachAnchor(
            id: 'calendar.view',
            child: SizedBox(height: 48, child: Text('월 주 3일 목록')),
          ),
        ],
      ),
    );
    Widget money() => const Scaffold(
      body: Column(
        children: [
          CoachAnchor(
            id: 'expenses.filter',
            child: SizedBox(height: 80, child: Text('수입 지출')),
          ),
          CoachAnchor(
            id: 'expenses.view',
            child: SizedBox(height: 48, child: Text('내역 달력')),
          ),
        ],
      ),
    );
    List<Widget> screens() => [home(), _screen('목표'), calendar(), money()];

    testWidgets('홈은 입력바 다섯 단계 뒤에 요약·기분 카드, 레벨 카드 — 가려진 카드는 굴려 보인다', (
      tester,
    ) async {
      await _pump(tester, screens: screens());
      expect(find.text('1 / 7'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await _next(tester);
      }
      expect(_title('오늘 요약과 기분'), findsOneWidget);
      expect(
        _hole(tester).contains(tester.getCenter(find.text('요약 카드'))),
        isTrue,
      );

      await _next(tester);
      expect(_title('레벨과 경험치(XP)'), findsOneWidget);
      expect(find.textContaining(keepAll('5 XP')), findsOneWidget);
      final hole = _hole(tester);
      final level = tester.getRect(find.text('레벨 카드'));
      expect(hole.contains(level.center), isTrue);
      // 입력바 위쪽, 화면 안에 들어와 있다.
      final bar = tester.getRect(find.byType(BottomInputBar));
      expect(hole.bottom, lessThan(bar.top));
      expect(hole.top, greaterThanOrEqualTo(0));
      expect(find.widgetWithText(FilledButton, '알겠어요'), findsOneWidget);
    });

    testWidgets('캘린더는 보는 방식 바꾸기부터', (tester) async {
      await _pump(
        tester,
        prefs: {'coach_tour_seen_v1_home': true},
        screens: screens(),
      );
      await tester.tap(find.text('캘린더'));
      await tester.pump();
      await _wait(tester);
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      expect(_title('월·주·3일·목록으로 보기'), findsOneWidget);
      expect(
        _hole(tester).contains(tester.getCenter(find.text('월 주 3일 목록'))),
        isTrue,
      );
    });

    testWidgets('가계부는 보는 방식 → 수입·지출 거르기 → + → 영수증', (tester) async {
      await _pump(
        tester,
        prefs: {'coach_tour_seen_v1_home': true},
        screens: screens(),
      );
      await tester.tap(find.text('가계부'));
      await tester.pump();
      await _wait(tester);
      await tester.pumpAndSettle();
      expect(find.text('1 / 4'), findsOneWidget);
      expect(_title('내역·달력·카테고리·주간으로 보기'), findsOneWidget);
      await _next(tester);
      expect(_title('수입·지출만 골라 보기'), findsOneWidget);
      expect(
        _hole(tester).contains(tester.getCenter(find.text('수입 지출'))),
        isTrue,
      );
    });
  });

  testWidgets('홈 카드가 늦게 그려져도(데이터 불러오는 중) 기다렸다가 함께 짚는다', (tester) async {
    await _pump(
      tester,
      screens: [
        const _LateHome(),
        _screen('목표'),
        _screen('캘린더'),
        _screen('가계부'),
      ],
    );
    expect(find.text('1 / 7'), findsOneWidget);
  });
}

/// 1초 동안 불러오는 중을 보이다가 카드를 그리는 홈(웹의 첫 DB 읽기처럼).
class _LateHome extends StatefulWidget {
  const _LateHome();

  @override
  State<_LateHome> createState() => _LateHomeState();
}

class _LateHomeState extends State<_LateHome> {
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 1), () {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: !_loaded
        ? const Center(child: Text('불러오는 중'))
        : const Column(
            children: [
              CoachAnchor(
                id: 'home.hero',
                child: SizedBox(height: 120, child: Text('요약 카드')),
              ),
              CoachAnchor(
                id: 'home.level',
                child: SizedBox(height: 100, child: Text('레벨 카드')),
              ),
            ],
          ),
  );
}

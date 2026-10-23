// 결제 알림 자동 기록의 화면 — 설정 줄(Android 뿐, 알림 접근 허용하기), 앞 화면의 결과
// 스낵바와 되돌리기, 가계부 행의 '결제 알림' 출처 표시.
import 'package:daily_app/core/platform/platform_caps.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/payments/data/payment_capture.dart';
import 'package:daily_app/features/payments/data/payment_gateway.dart';
import 'package:daily_app/features/payments/payment_capture_flow.dart';
import 'package:daily_app/features/payments/widgets/payment_settings_section.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_payment_gateway.dart';

final _at = DateTime(2026, 10, 21, 12, 30);

class _Expenses extends ExpensesRepository {
  final inserted = <Map<String, Object?>>[];
  final deleted = <int>[];

  @override
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async {
    inserted.add({
      'amount': amount,
      'category': category,
      'merchant': merchant,
      'date': date,
      'source': source,
    });
    return inserted.length;
  }

  @override
  Future<String?> topCategoryForMerchant(String merchant) async => null;

  @override
  Future<void> deleteExpense(int id) async => deleted.add(id);

  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => const [];
}

Widget _app({required Widget home, ThemeData? theme, double textScale = 1}) =>
    MaterialApp(
      theme: theme ?? AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ko'),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: home,
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('설정 > 결제 알림으로 자동 기록', () {
    Future<void> pump(
      WidgetTester tester,
      PaymentCapture capture, {
      ThemeData? theme,
      double textScale = 1,
      Size? size,
    }) async {
      if (size != null) {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
      }
      await tester.pumpWidget(
        _app(
          theme: theme,
          textScale: textScale,
          home: Scaffold(
            body: ListView(
              // 매번 새 상태로(같은 자리의 위젯은 앞의 통로를 이어 쓴다).
              children: [
                PaymentSettingsSection(key: UniqueKey(), capture: capture),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Android 에서만 보인다(iOS·macOS·Windows·Linux 는 그리지 않는다)', (
      tester,
    ) async {
      for (final os in ['android', 'ios', 'macos', 'windows', 'linux']) {
        final gateway = MethodChannelPaymentGateway(
          supported: PlatformCaps.forOs(os).paymentCapture,
        );
        await pump(tester, PaymentCapture(gateway: gateway));
        expect(
          find.text(keepAll('결제 알림으로 자동 기록')),
          os == 'android' ? findsOneWidget : findsNothing,
          reason: os,
        );
      }
    });

    testWidgets('켜면 저장되고, 알림 접근이 없으면 허용하기 줄이 시스템 설정을 연다', (tester) async {
      final gateway = FakePaymentGateway();
      final capture = PaymentCapture(gateway: gateway);
      await pump(tester, capture);
      expect(
        find.text(keepAll('알림 접근 허용하기')),
        findsNothing,
        reason: '꺼져 있으면 묻지 않는다',
      );

      await tester.tap(find.text(keepAll('결제 알림으로 자동 기록')));
      await tester.pumpAndSettle();
      expect(await capture.isEnabled(), isTrue);
      expect(find.text(keepAll('알림 접근을 허용해야 기록을 시작해요')), findsOneWidget);

      await tester.tap(find.text(keepAll('알림 접근 허용하기')));
      await tester.pumpAndSettle();
      expect(gateway.opened, 1);
    });

    testWidgets('시스템 설정에서 허용하고 돌아오면 허용하기 줄이 사라지고 기록 중이라고 알린다', (tester) async {
      SharedPreferences.setMockInitialValues({'payment_capture_enabled': true});
      final gateway = FakePaymentGateway();
      await pump(tester, PaymentCapture(gateway: gateway));
      expect(find.text(keepAll('알림 접근 허용하기')), findsOneWidget);

      gateway.granted = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(keepAll('알림 접근 허용하기')), findsNothing);
      expect(find.text(keepAll('결제 알림을 읽어 가계부에 적고 있어요')), findsOneWidget);
    });

    testWidgets('320dp·큰 글씨에서도 두 팔레트·밝기 모두 넘치지 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({'payment_capture_enabled': true});
      for (final palette in ThemePalette.values) {
        for (final theme in [
          AppTheme.light(palette: palette),
          AppTheme.dark(palette: palette),
        ]) {
          await pump(
            tester,
            PaymentCapture(gateway: FakePaymentGateway()),
            theme: theme,
            textScale: 2.0,
            size: const Size(320, 900),
          );
          expect(tester.takeException(), isNull);
          expect(find.text(keepAll('알림 접근 허용하기')), findsOneWidget);
        }
      }
    });
  });

  group('앞 화면에서 비우기', () {
    late _Expenses repo;
    late FakePaymentGateway gateway;
    late PaymentCapture capture;

    setUp(() {
      SharedPreferences.setMockInitialValues({'payment_capture_enabled': true});
      repo = _Expenses();
      gateway = FakePaymentGateway();
      capture = PaymentCapture(gateway: gateway, repo: repo);
    });

    Future<void> drain(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: _app(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      drainPaymentsInForeground(context, capture: capture),
                  child: const Text('비우기'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('비우기'));
      await tester.pumpAndSettle();
    }

    testWidgets('한 건이면 가게와 금액을 알리고, 되돌리면 그 행을 지운다', (tester) async {
      gateway.queue.add(paymentLine(4500, '카카오페이|결제 완료 · 스타벅스', _at));
      await drain(tester);
      expect(find.text(keepAll('결제 알림으로 스타벅스 4,500원을 적었어요')), findsOneWidget);
      expect(repo.inserted.single['source'], expenseSourcePayment);
      expect(repo.inserted.single['category'], '카페');

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(repo.deleted, [1]);
    });

    testWidgets('여러 건이면 건수를 알린다', (tester) async {
      gateway.queue
        ..add(paymentLine(4500, '스타벅스 결제', _at))
        ..add(
          paymentLine(12000, '김밥천국 승인', _at.add(const Duration(minutes: 30))),
        );
      await drain(tester);
      expect(find.text(keepAll('결제 알림으로 지출 2건을 적었어요')), findsOneWidget);
    });

    testWidgets('적은 것이 없으면 스낵바를 띄우지 않는다', (tester) async {
      await drain(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(gateway.drains, 1);
    });
  });

  testWidgets('가계부 행은 결제 알림으로 적은 지출에 출처를 보인다', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final today = DateTime.now();
    final month = ym(today);
    final day = ymd(DateTime(today.year, today.month, 1));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          expensesRepositoryProvider.overrideWithValue(_Expenses()),
          expensesProvider.overrideWith(
            (ref, m) async => m == month
                ? [
                    {
                      'id': 1,
                      'date': day,
                      'amount': 4500,
                      'category': '카페',
                      'merchant': '스타벅스',
                      'source': expenseSourcePayment,
                      'created_at': '$day 09:00:00',
                    },
                  ]
                : <Map<String, dynamic>>[],
          ),
          incomesProvider.overrideWith(
            (ref, m) async => <Map<String, dynamic>>[],
          ),
          budgetsProvider.overrideWith((ref) async => []),
        ],
        child: _app(home: const ExpensesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('카페 · 결제 알림'), findsOneWidget);
  });
}

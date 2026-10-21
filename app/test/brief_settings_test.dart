// 설정의 아침 브리핑·저녁 한 줄 기록 줄 — 스위치·시각이 저장되고 그 자리에서 다시 걸린다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/nudge/data/morning_brief.dart';
import 'package:daily_app/features/settings/presentation/settings_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<MethodCall> calls;

  setUpAll(() {
    sqfliteFfiInit();
    // 위젯 테스트의 가짜 시간 안에서는 별도 isolate 의 SQLite 응답이 오지 않는다 —
    // 같은 isolate 에서 돌리는 팩토리로 아침 브리핑의 DB 조회가 끝까지 돈다.
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    calls = [];
    // 기본 테스트 플랫폼(Android)의 플러그인으로 실제 예약 경로를 돈다.
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    NotificationService.debugReset();
    NotificationService.debugUsePlugin = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'initialize' => true,
            'canScheduleExactNotifications' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    NotificationService.debugUsePlugin = false;
    NotificationService.debugReset();
  });

  List<int> scheduledIds() => [
    for (final c in calls.where((c) => c.method == 'zonedSchedule'))
      (c.arguments as Map<Object?, Object?>)['id'] as int,
  ];

  Future<void> pump(
    WidgetTester tester, {
    TimeOfDay? picked,
    ThemeData? theme,
    double textScale = 1.0,
    Size? size,
  }) async {
    if (size != null) {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: ListView(
              children: [
                NotificationSettingsSection(pickTime: (_, _) async => picked),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Iterable<SwitchListTile> switches(WidgetTester tester) =>
      tester.widgetList<SwitchListTile>(find.byType(SwitchListTile));

  testWidgets('기본은 둘 다 켜짐이고 08:00·21:00 이다', (tester) async {
    await pump(tester);
    expect(switches(tester).map((s) => s.value), [true, true]);
    expect(find.text('오전 8:00'), findsOneWidget);
    expect(find.text('오후 9:00'), findsOneWidget);
  });

  testWidgets('아침 브리핑을 끄면 저장되고, 걸린 알림을 내리며, 시각 줄이 잠긴다', (tester) async {
    await pump(tester);
    await tester.tap(find.text('아침 브리핑'));
    await tester.pumpAndSettle();

    expect(await DailyBriefSettings().morningEnabled(), isFalse);
    expect(scheduledIds(), [EveningPrompt.notificationId]);
    expect(
      calls.any(
        (c) =>
            c.method == 'cancel' &&
            (c.arguments as Map)['id'] == MorningBrief.notificationId,
      ),
      isTrue,
    );
    // 스위치 줄 안에도 ListTile 이 있어 시각 줄은 제목으로 찾는다.
    final timeRows = tester.widgetList<ListTile>(
      find.widgetWithText(ListTile, '알림 시각'),
    );
    expect(timeRows.first.enabled, isFalse);
    expect(timeRows.last.enabled, isTrue);
  });

  testWidgets('시각을 고르면 저장되고 그 시각으로 다시 건다', (tester) async {
    await pump(tester, picked: const TimeOfDay(hour: 6, minute: 30));
    await tester.tap(find.text('오전 8:00'));
    await tester.pumpAndSettle();

    expect(find.text('오전 6:30'), findsOneWidget);
    expect(await DailyBriefSettings().morningTime(), '06:30');
    final morning = calls.lastWhere(
      (c) =>
          c.method == 'zonedSchedule' &&
          (c.arguments as Map)['id'] == MorningBrief.notificationId,
    );
    final when = DateTime.parse(
      (morning.arguments as Map)['scheduledDateTimeISO8601'] as String,
    ).toLocal();
    expect((when.hour, when.minute), (6, 30));
  });

  testWidgets('선택을 취소하면 아무것도 바꾸지 않는다', (tester) async {
    await pump(tester);
    await tester.tap(find.text('오후 9:00'));
    await tester.pumpAndSettle();
    expect(find.text('오후 9:00'), findsOneWidget);
    expect(scheduledIds(), isEmpty);
  });

  testWidgets('320dp·큰 글씨에서도 두 팔레트 모두 넘치지 않는다', (tester) async {
    for (final palette in ThemePalette.values) {
      for (final theme in [
        AppTheme.light(palette: palette),
        AppTheme.dark(palette: palette),
      ]) {
        await pump(
          tester,
          theme: theme,
          textScale: 2.0,
          size: const Size(320, 900),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('아침 브리핑'), findsOneWidget);
      }
    }
  });
}

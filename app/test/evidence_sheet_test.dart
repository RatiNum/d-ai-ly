// 근거 보기 — 결과 알림의 본문 링크로 여는 "어떻게 이해했나요" 시트.
//
// 서버가 '저녁'만 듣고 19:00 을 지어낸 회식 문장을 입력바로 끝까지 보내, 링크 → 시트 →
// 원문 밑줄 → '문장에 맞춰 바로잡은 것'의 지운 시각까지 본다. 링크는 되돌리기 버튼을 밀어내지
// 않는다. 320dp·글자 200%·두 팔레트·밝음/어둠에서 넘치지 않는다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:daily_app/features/input/data/input_evidence.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/input/widgets/evidence_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/app_snack.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  _Api(this.response);

  final Map<String, dynamic> response;

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => response;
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

class _FakeCalendar extends CalendarRepository {
  final events = <int, Map<String, Object?>>{};

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    final id = events.length + 1;
    events[id] = {'title': title, 'date': date, 'time': time};
    return id;
  }
}

Map<String, dynamic> _done(List<Map<String, dynamic>> calls) => {
  'success': true,
  'message': '처리했어요.',
  'functions_called': calls,
};

/// 원문 Text.rich 에서 밑줄 친 조각들(글자, 밑줄 모양).
List<(String, TextDecorationStyle?)> _underlined(WidgetTester tester) {
  final rich = tester.widget<Text>(
    find.byKey(const ValueKey('evidence-sentence')),
  );
  final out = <(String, TextDecorationStyle?)>[];
  rich.textSpan!.visitChildren((span) {
    if (span is TextSpan &&
        span.style?.decoration == TextDecoration.underline &&
        span.text != null) {
      out.add((span.text!, span.style!.decorationStyle));
    }
    return true;
  });
  return out;
}

void main() {
  late _FakeCalendar calendar;

  Future<void> pump(WidgetTester tester, Map<String, dynamic> response) async {
    SharedPreferences.setMockInitialValues({});
    NotificationService.debugReset();
    addTearDown(NotificationService.debugReset);
    calendar = _FakeCalendar();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(_Api(response)),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          calendarRepositoryProvider.overrideWithValue(calendar),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('ko'),
          home: Scaffold(bottomNavigationBar: BottomInputBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
  }

  testWidgets('회식: 결과 알림의 링크로 시트를 열면 밑줄과 저녁의 기본 시각이 보인다', (tester) async {
    await pump(
      tester,
      _done([
        {
          'name': 'add_calendar',
          'arguments': {'title': '회식', 'date': '2026-11-12', 'time': '19:00'},
        },
      ]),
    );
    await submit(tester, '이번주 금욜 저녁 회식 있음');

    // 모델이 지어낸 19:00 대신 '저녁'의 기본 시각 18:00 으로 저장했다.
    expect(calendar.events.values.single['time'], '18:00');
    expect(find.text('근거 보기'), findsOneWidget);
    // 버튼 자리는 그대로 되돌리기다.
    expect(find.byType(SnackBarAction), findsOneWidget);
    expect(find.text('되돌리기'), findsOneWidget);
    // 앱이 정한 시각이라 '종일로' 칩으로 바로 되돌릴 수 있다.
    expect(find.byKey(const Key('fix-all-day')), findsOneWidget);

    await tester.tap(find.text('근거 보기'));
    await tester.pumpAndSettle();

    expect(find.text('어떻게 이해했나요'), findsOneWidget);
    expect(_underlined(tester), [
      ('이번주 금요일', TextDecorationStyle.solid),
      ('저녁', TextDecorationStyle.double),
      ('회식', TextDecorationStyle.dotted),
    ]);
    // 입력 정규화가 '금욜'을 폈다 — 친 문장을 먼저 밝힌다.
    expect(find.byKey(const ValueKey('evidence-typed')), findsOneWidget);
    expect(find.text('문장에 맞춰 바로잡은 것'), findsOneWidget);
    expect(
      find.text(keepAll('시각 없이 ‘저녁’이라고만 해서 기본 시각 오후 6:00(으)로 넣었어요')),
      findsOneWidget,
    );
    // 지운 기록은 같은 일정에 겹쳐 보이지 않는다.
    expect(
      find.textContaining(keepAll('지우고 종일 일정으로'), findRichText: true),
      findsNothing,
    );
    expect(
      find.textContaining(keepAll('의 기본 시각이에요'), findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('명시 시각·날짜: 바로잡은 것이 없다고 말하고, 오늘 기준 계산을 밝힌다', (tester) async {
    await pump(
      tester,
      _done([
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'time': '15:00'},
        },
      ]),
    );
    await submit(tester, '내일 오후 3시 치과');
    await tester.tap(find.text('근거 보기'));
    await tester.pumpAndSettle();

    expect(_underlined(tester).map((s) => s.$1), ['내일', '오후 3시', '치과']);
    expect(find.text(keepAll('바로잡은 것 없이 문장 그대로 저장했어요.')), findsOneWidget);
    expect(
      find.textContaining(keepAll('오늘 기준으로 계산'), findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining(keepAll('15:00'), findRichText: true),
      findsOneWidget,
      reason: "'오후 3시' → 15:00",
    );
  });

  // ── 좁은 화면·큰 글씨 ─────────────────────────────────────────────

  InputEvidence richEvidence() {
    const text = '이번주 금욜 저녁 회식 있음, 점심값 만오천원 썼어';
    final now = DateTime(2026, 11, 9, 10);
    final h = harmonizeBackendCallsWithNotes(
      [
        {
          'name': 'add_calendar',
          'arguments': {'title': '회식', 'date': '2026-11-12', 'time': '19:00'},
        },
        {
          'name': 'add_expense',
          'arguments': {'amount': 15000, 'category': '식비'},
        },
      ],
      text,
      now: now,
    );
    return buildInputEvidence(
      text: text,
      origin: EvidenceOrigin.server,
      calls: h.calls,
      applied: const [
        AppliedRecord(kind: 'calendar', id: 1, title: '회식', date: '2026-11-13'),
        AppliedRecord(
          kind: 'expense',
          id: 2,
          title: '식비',
          amount: 15000,
          category: '식비',
        ),
      ],
      appliedFrom: const [0, 1],
      notes: h.notes,
      now: now,
    );
  }

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '320dp·글자 200%에서 시트와 알림이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final evidence = richEvidence();
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('ko'),
              theme: dark
                  ? AppTheme.dark(palette: palette)
                  : AppTheme.light(palette: palette),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => showEvidenceSheet(context, evidence),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          expect(find.text('어떻게 이해했나요'), findsOneWidget);
          // 끝까지 밀어 마지막 칸까지 그려 본다.
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(0, -4000),
          );
          await tester.pumpAndSettle();
          expect(find.text('문장에 맞춰 바로잡은 것'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // 결과 알림 — 본문 링크와 되돌리기 버튼이 함께 들어간다.
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();
          final messenger = tester.state<ScaffoldMessengerState>(
            find.byType(ScaffoldMessenger),
          );
          showAppSnack(
            messenger,
            '이번 주 금요일 회식 일정을 넣었어요',
            actionLabel: '되돌리기',
            onAction: () {},
            detailsLabel: '근거 보기',
            onDetails: () {},
          );
          await tester.pumpAndSettle();
          expect(find.text('근거 보기'), findsOneWidget);
          expect(find.text('되돌리기'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

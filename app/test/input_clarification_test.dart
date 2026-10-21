// 되묻기에 탭으로 답하고 대화가 이어지는가 — 입력바 끝에서 끝까지.
//
// 예전에는 서버가 되물으면 질문만 스낵바로 뜨고 입력창이 비어, 문장 전체를 다시 쳐야
// 했다. 이제 질문이 입력바 위에 칩과 함께 남고, 칩(또는 짧게 친 답)을 원문과 합친 한
// 문장이 평소 경로로 다시 간다. macOS 시연(마우스·키보드)이 기준 플랫폼이다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 받은 문장마다 정해 둔 응답을 돌려주는 백엔드. 받은 문장을 순서대로 남긴다.
class _Api extends ApiService {
  _Api(this.replies);

  final Map<String, Map<String, dynamic>> replies;
  final texts = <String>[];

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    texts.add(text);
    return replies[text] ??
        {'success': true, 'message': '처리했어요.', 'functions_called': []};
  }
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
  final events = <Map<String, Object?>>[];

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
    events.add({'title': title, 'date': date, 'time': time});
    return events.length;
  }
}

Map<String, dynamic> _ask(
  String question,
  List<String> missing, {
  String intent = 'add_calendar',
}) => {
  'success': true,
  'needs_clarification': true,
  'message': question,
  'functions_called': [
    {
      'name': 'request_clarification',
      'arguments': {
        'intent': intent,
        'missing_fields': missing,
        'question_ko': question,
      },
    },
  ],
};

Map<String, dynamic> _event(String title, String time) => {
  'success': true,
  'message': '처리했어요.',
  'functions_called': [
    {
      'name': 'add_calendar',
      'arguments': {'title': title, 'time': time},
    },
  ],
};

void main() {
  late _Api api;
  late _FakeCalendar calendar;

  Future<void> pump(
    WidgetTester tester,
    Map<String, Map<String, dynamic>> replies, {
    List<String> goals = const [],
    ThemeData? theme,
  }) async {
    SharedPreferences.setMockInitialValues({});
    api = _Api(replies);
    calendar = _FakeCalendar();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          calendarRepositoryProvider.overrideWithValue(calendar),
          activeGoalsProvider.overrideWith(
            (ref) async => [
              for (final (i, g) in goals.indexed) {'id': i + 1, 'title': g},
            ],
          ),
        ],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const Scaffold(bottomNavigationBar: BottomInputBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(); // 글자가 생겨야 마이크 자리가 보내기로 바뀐다
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
  }

  testWidgets('시각을 물으면 칩이 뜨고, 칩을 누르면 원문과 합친 문장이 저장된다', (tester) async {
    await pump(tester, {
      '내일 회의': _ask('몇 시로 할까요?', ['time']),
      '내일 오후 3시 회의': _event('회의', '15:00'),
    });
    await submit(tester, '내일 회의');

    // 질문은 입력바 위에 — 같은 질문을 스낵바로 겹쳐 띄우지 않는다.
    expect(find.text(keepAll('몇 시로 할까요?')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('시간 고르기'), findsOneWidget);
    expect(calendar.events, isEmpty);

    await tester.tap(find.text('오후 3:00'));
    await tester.pumpAndSettle();

    expect(api.texts, ['내일 회의', '내일 오후 3시 회의']);
    final saved = calendar.events.single;
    expect(saved['title'], '회의');
    expect(saved['time'], '15:00');
    expect(saved['date'], ymd(DateTime.now().add(const Duration(days: 1))));
    // 답했으니 질문은 내려간다.
    expect(find.text(keepAll('몇 시로 할까요?')), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('오전/오후를 물으면 문장의 시가 붙은 칩 두 개 — 고른 쪽을 그 시 앞에 넣는다', (tester) async {
    await pump(tester, {
      '8시 회의': _ask('8시는 오전인가요, 오후인가요?', ['time']),
      '오후 8시 회의': _event('회의', '20:00'),
    });
    await submit(tester, '8시 회의');

    expect(find.text('오전 8시'), findsOneWidget);
    expect(find.text('오후 8시'), findsOneWidget);
    await tester.tap(find.text('오후 8시'));
    await tester.pumpAndSettle();

    expect(api.texts.last, '오후 8시 회의');
    expect(calendar.events.single['time'], '20:00');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('목표를 물으면 진행 중인 목표가 칩으로 뜨고, 짧게 쳐서 답해도 이어진다', (tester) async {
    await pump(
      tester,
      {
        '그거 다음 주로 미뤄줘': _ask('어느 목표를 말씀하시는지 알려주세요.', [
          'goal_hint',
        ], intent: 'reschedule_goal'),
      },
      goals: ['토익 900점', '매일 헬스'],
    );
    await submit(tester, '그거 다음 주로 미뤄줘');

    expect(find.text('토익 900점'), findsOneWidget);
    expect(find.text('매일 헬스'), findsOneWidget);
    // 입력창 안내도 답을 기다린다고 말한다.
    expect(find.text('답을 고르거나 직접 입력해 주세요'), findsOneWidget);

    await submit(tester, '토익');
    expect(api.texts.last, '토익 다음 주로 미뤄줘');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('답이 아닌 새 문장을 치면 되묻기를 내려놓고 그 문장만 보낸다', (tester) async {
    await pump(
      tester,
      {
        '그거 다음 주로 미뤄줘': _ask('어느 목표를 말씀하시는지 알려주세요.', ['goal_hint']),
      },
      goals: ['토익 900점'],
    );
    await submit(tester, '그거 다음 주로 미뤄줘');
    expect(find.text('토익 900점'), findsOneWidget);

    await submit(tester, '내일 3시 치과');
    expect(api.texts.last, '내일 3시 치과');
    expect(find.text('토익 900점'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Esc 와 × 로 되묻기를 내려놓는다', (tester) async {
    await pump(tester, {
      '내일 회의': _ask('몇 시로 할까요?', ['time']),
    });
    await submit(tester, '내일 회의');
    expect(find.text(keepAll('몇 시로 할까요?')), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text(keepAll('몇 시로 할까요?')), findsNothing);

    await submit(tester, '내일 회의');
    await tester.tap(find.byTooltip('질문 닫기'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('몇 시로 할까요?')), findsNothing);
    // 내려놓은 뒤 친 말은 원문과 합치지 않는다.
    await submit(tester, '오후 3시');
    expect(api.texts.last, '오후 3시');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('날짜 고르기 칩은 날짜 선택기를 열고, 고른 날을 원문 앞에 붙인다', (tester) async {
    await pump(tester, {
      '회의 잡아줘': _ask('언제로 잡을까요?', ['date']),
    });
    await submit(tester, '회의 잡아줘');
    await tester.tap(find.text('날짜 고르기'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    expect(api.texts.last, '${now.month}월 ${now.day}일 회의 잡아줘');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '좁은 칸·큰 글씨에서도 질문과 칩이 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 700);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(
            tester,
            {
              '그거 미뤄줘': _ask('어느 목표를 말씀하시는지 알려주세요. 진행 중인 목표에서 골라 주세요.', [
                'goal_hint',
              ]),
            },
            goals: ['토익 900점 넘기기 프로젝트 장기 목표', '매일 헬스', '독서'],
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
          );
          await submit(tester, '그거 미뤄줘');
          expect(find.text('매일 헬스'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    }
  }
}

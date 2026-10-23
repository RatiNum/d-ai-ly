// 입력바 결과 스낵바 — 저장된 값으로 만든 문장과 '되돌리기'.
//
// "처리했어요!"만 뜨던 때는 무엇이 저장됐는지 화면을 열어 봐야 알았다(10-06 리허설).
// 백엔드가 성공한 경로를 끝까지 돌려 문장·버튼·되돌리기까지 본다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/settings/app_prefs.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 정해 둔 /parse 응답을 돌려주는 백엔드.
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
  final deleted = <int>[];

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

  @override
  Future<void> deleteEvent(int id) async {
    deleted.add(id);
    events.remove(id);
  }
}

Map<String, dynamic> _done(List<Map<String, dynamic>> calls) => {
  'success': true,
  'message': '처리했어요.',
  'functions_called': calls,
};

void main() {
  late _FakeCalendar calendar;

  Future<void> pump(WidgetTester tester, Map<String, dynamic> response) async {
    SharedPreferences.setMockInitialValues({});
    // 알림 초기화는 한 번만 도는 정적 Future 다 — 앞 테스트의 가짜 시간에서 만든 것을
    // 기다리면 끝나지 않으니 테스트마다 새로 만든다.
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
    await tester.pump(); // 글자가 생겨야 마이크 자리가 보내기로 바뀐다
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
  }

  testWidgets('저장한 일정을 문장으로 알리고, 되돌리기를 누르면 그 일정을 지운다', (tester) async {
    await pump(
      tester,
      _done([
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'time': '15:00'},
        },
      ]),
    );
    // 날짜는 문장의 '내일'을 앱 규칙이 계산한다(서버 값과 무관).
    await submit(tester, '내일 오후 3시 치과');

    expect(calendar.events, hasLength(1));
    expect(find.text(keepAll('내일 오후 3:00 치과 일정을 넣었어요')), findsOneWidget);
    expect(find.text(keepAll('처리했어요!')), findsNothing);
    expect(find.text('되돌리기'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();

    expect(calendar.deleted, [1]);
    expect(calendar.events, isEmpty);
    expect(find.text(keepAll('방금 저장한 것을 되돌렸어요')), findsOneWidget);
  });

  testWidgets('반복 일정은 문장만 — 되돌리기 버튼이 없다', (tester) async {
    await pump(
      tester,
      _done([
        {
          'name': 'add_calendar',
          // '매주 월요일'은 날짜 표현이 아니라 규칙이 덮지 않는다 — 기준일은 서버 값.
          'arguments': {
            'title': '팀 회의',
            'date': '2026-10-12',
            'time': '09:00',
            'repeat': 'weekly',
          },
        },
      ]),
    );
    await submit(tester, '매주 월요일 오전 9시 팀 회의');

    expect(calendar.events.values.single['title'], '팀 회의');
    expect(find.text(keepAll('매주 월요일 오전 9:00 팀 회의 일정을 넣었어요')), findsOneWidget);
    // 오전/오후 정정 버튼도 아니어야 한다 — 버튼 자체가 없다.
    expect(find.byType(SnackBarAction), findsNothing);
  });

  testWidgets('저장한 것이 없으면 서버의 일반 완료 문구 대신 앱 문구', (tester) async {
    await pump(tester, _done(const []));
    await submit(tester, '고마워');

    expect(find.text(keepAll('처리했어요!')), findsOneWidget);
    expect(find.text(keepAll('처리했어요.')), findsNothing);
    expect(find.text('되돌리기'), findsNothing);
  });

  // 테스트에서는 알림 플러그인이 없어 알람 예약이 늘 실패한다 — 알림이 꺼진 기기와 같다.
  const unavailable =
      '이 기기에서는 알람을 맞출 수 없어요. 알림이 꺼져 있다면 기기 설정에서 D-AI-LY 알림을 켜 주세요.';

  testWidgets('알람만 맞추지 못하면 처리했어요 대신 맞출 수 없다고 알리고, 문장은 입력창에 남긴다', (
    tester,
  ) async {
    await pump(
      tester,
      _done([
        {
          'name': 'set_alarm',
          'arguments': {'label': '기상', 'time': '07:00'},
        },
      ]),
    );
    await submit(tester, '아침 7시 기상 알람');

    expect(find.text(keepAll(unavailable)), findsOneWidget);
    expect(find.text(keepAll('처리했어요!')), findsNothing);
    expect(find.text('되돌리기'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '아침 7시 기상 알람',
      reason: '알림을 켠 뒤 다시 보내면 된다',
    );
  });

  testWidgets('함께 저장한 것이 있으면 그 문장 아래 줄로 알리고, 되돌리기는 남긴다', (tester) async {
    await pump(
      tester,
      _done([
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'time': '15:00'},
        },
        {
          'name': 'set_alarm',
          'arguments': {'label': '약', 'time': '20:00'},
        },
      ]),
    );
    await submit(tester, '내일 오후 3시 치과, 저녁 8시 약 알람');

    expect(calendar.events, hasLength(1));
    expect(
      find.text(keepAll('내일 오후 3:00 치과 일정을 넣었어요\n$unavailable')),
      findsOneWidget,
    );
    expect(find.text('되돌리기'), findsOneWidget);
  });

  testWidgets('저장과 함께 온 되묻기 — 결과 문장은 스낵바, 질문은 답 칩과 함께 입력바 위', (tester) async {
    await pump(tester, {
      'success': true,
      'message': '8시는 오전인가요, 오후인가요?',
      'needs_clarification': true,
      'functions_called': [
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'time': '15:00'},
        },
        {
          'name': 'request_clarification',
          'arguments': {'question_ko': '8시는 오전인가요, 오후인가요?'},
        },
      ],
    });
    await submit(tester, '내일 오후 3시 치과, 8시 알람');

    expect(find.text(keepAll('내일 오후 3:00 치과 일정을 넣었어요')), findsOneWidget);
    expect(find.text(keepAll('8시는 오전인가요, 오후인가요?')), findsOneWidget);
    expect(find.text('오전 8시'), findsOneWidget);
    expect(find.text('오후 8시'), findsOneWidget);
  });

  testWidgets('저장과 함께 온 되묻기가 어느 조각인지 모르면 질문을 둘째 줄로 남긴다', (tester) async {
    await pump(tester, {
      'success': true,
      'message': '어떤 일정을 넣을까요?',
      'needs_clarification': true,
      'functions_called': [
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'time': '15:00'},
        },
        {
          'name': 'request_clarification',
          'arguments': {'question_ko': '어떤 일정을 넣을까요?'},
        },
      ],
    });
    await submit(tester, '내일 오후 3시 치과, 그리고 일정 하나 더');

    expect(
      find.text(keepAll('내일 오후 3:00 치과 일정을 넣었어요\n어떤 일정을 넣을까요?')),
      findsOneWidget,
    );
  });

  testWidgets('오전·오후를 규칙이 고른 시각이면 결과 문장에 정정 버튼이 붙고 되돌리기는 없다', (tester) async {
    await pump(
      tester,
      _done([
        {
          'name': 'add_calendar',
          'arguments': {'title': '약속', 'time': '20:00', 'ampm_inferred': 1},
        },
      ]),
    );
    await submit(tester, '내일 8시 약속');

    expect(find.text(keepAll('내일 오후 8:00 약속 일정을 넣었어요')), findsOneWidget);
    expect(find.text('오전으로'), findsOneWidget);
    expect(find.text('되돌리기'), findsNothing);
  });

  testWidgets('선행 초안 설정을 켜면 다시 시작하지 않아도 다음 제출부터 쓴다', (tester) async {
    final model = _CountingModel();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(
            _Api(
              _done([
                {
                  'name': 'add_calendar',
                  'arguments': {'title': '치과', 'time': '15:00'},
                },
              ]),
            ),
          ),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(model),
          calendarRepositoryProvider.overrideWithValue(_FakeCalendar()),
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

    await submit(tester, '내일 3시 치과');
    expect(model.calls, 0);

    // 입력바가 떠 있는 동안 설정 화면에서 켠 것과 같다.
    await AppPrefs().setDraftPreview(true);
    await submit(tester, '모레 3시 치과');
    expect(model.calls, 1);
  });
}

class _CountingModel implements OnDeviceLlm {
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    calls++;
    return const [];
  }
}

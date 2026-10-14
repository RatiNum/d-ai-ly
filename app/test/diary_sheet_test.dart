// 하루 한 줄 일기 시트 — 정리하기 → 체크 목록 → 고른 것만 기록하고 원문을 기기 기록에 남긴다.
import 'dart:async';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/diary/widgets/diary_sheet.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/mood/data/mood_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ApiService {
  String? mode;
  final texts = <String>[];

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    this.mode = mode;
    texts.add(text);
    return {
      'success': true,
      'functions_called': [
        {
          'name': 'complete_task',
          'arguments': {'task_hint': '헬스'},
        },
        {
          'name': 'record_mood',
          'arguments': {'level': 2, 'note': '회의 준비가 힘들다'},
        },
      ],
    };
  }
}

class _Online extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

class _Tasks extends TasksRepository {
  String? completed;

  @override
  Future<Map<String, dynamic>?> findOpenTaskByHint(String hint) async =>
      hint == '헬스' ? {'id': 1, 'title': '헬스장 가기', 'goal_id': 1} : null;

  @override
  Future<Map<String, dynamic>?> completeTaskByHint(String hint) async {
    completed = hint;
    return {'id': 1, 'goal_id': 1};
  }
}

class _Mood extends MoodRepository {
  final saved = <int>[];

  @override
  Future<int> insertMood(int level, {String? note}) async {
    saved.add(level);
    return 1;
  }
}

class _Log extends InteractionRepository {
  String? text;
  String? source;

  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    text = inputText;
    this.source = source;
    return 1;
  }
}

void main() {
  Future<void> open(
    WidgetTester tester, {
    required _Api api,
    required _Tasks tasks,
    required _Mood mood,
    required _Log log,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Online()),
          tasksRepositoryProvider.overrideWithValue(tasks),
          moodRepositoryProvider.overrideWithValue(mood),
          interactionRepositoryProvider.overrideWithValue(log),
          ampmPreferenceProvider.overrideWith((_) async => const {}),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => DiarySheet.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('정리한 뒤 문장을 고치면 낡은 목록은 기록하지 않고 다시 정리하게 한다', (tester) async {
    final api = _Api(), tasks = _Tasks(), mood = _Mood(), log = _Log();
    await open(tester, api: api, tasks: tasks, mood: mood, log: log);
    await tester.enterText(find.byType(TextField), '저녁엔 헬스 다녀왔고 좀 힘들다');
    await tester.tap(find.text('정리하기'));
    await tester.pumpAndSettle();
    expect(find.text('2개 기록'), findsOneWidget);

    // 정리 뒤 문장을 고친다 — 기록 버튼 대신 정리하기, 체크도 막힌다.
    await tester.enterText(find.byType(TextField), '저녁엔 요가 다녀왔고 좀 힘들다');
    await tester.pump();
    expect(find.text('2개 기록'), findsNothing);
    expect(find.text('정리하기'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
          .onChanged,
      isNull,
    );

    // 원래 문장으로 되돌리면 다시 기록할 수 있다(같은 문장의 같은 목록).
    await tester.enterText(find.byType(TextField), '저녁엔 헬스 다녀왔고 좀 힘들다 ');
    await tester.pump();
    expect(find.text('2개 기록'), findsOneWidget);

    // 고친 문장을 다시 정리해야 기록 버튼이 돌아오고, 기록은 새 문장으로 남는다.
    await tester.enterText(find.byType(TextField), '저녁엔 요가 다녀왔고 좀 힘들다');
    await tester.pump();
    await tester.tap(find.text('정리하기'));
    await tester.pumpAndSettle();
    expect(api.texts, ['저녁엔 헬스 다녀왔고 좀 힘들다', '저녁엔 요가 다녀왔고 좀 힘들다']);
    await tester.tap(find.text('2개 기록'));
    await tester.pumpAndSettle();
    expect(log.text, '저녁엔 요가 다녀왔고 좀 힘들다');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('정리하기 → 두 줄 → 기분만 남기고 기록', (tester) async {
    final api = _Api(), tasks = _Tasks(), mood = _Mood(), log = _Log();
    await open(tester, api: api, tasks: tasks, mood: mood, log: log);
    await tester.enterText(find.byType(TextField), '저녁엔 헬스 다녀왔고 회의 준비 좀 힘들다');
    await tester.tap(find.text('정리하기'));
    await tester.pumpAndSettle();

    expect(api.mode, 'diary');
    expect(find.text('헬스장 가기'), findsOneWidget);
    expect(find.text('🙁'), findsOneWidget);
    expect(find.text('2개 기록'), findsOneWidget);

    await tester.tap(find.text('헬스장 가기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1개 기록'));
    await tester.pumpAndSettle();

    expect(mood.saved, [2]);
    expect(tasks.completed, isNull, reason: '해제한 할 일은 완료 처리하지 않는다');
    expect(log.text, '저녁엔 헬스 다녀왔고 회의 준비 좀 힘들다');
    expect(log.source, 'diary');
    expect(find.text(keepAll('일기에서 1개를 기록했어요.')), findsOneWidget);
  });

  Widget sheetApp(List<Override> overrides) => ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      locale: const Locale('ko'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => DiarySheet.show(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );

  testWidgets('기록을 두 번 눌러도 한 번만 저장하고 아래 화면은 닫지 않는다', (tester) async {
    final mood = _SlowMood();
    await tester.pumpWidget(
      sheetApp([
        apiServiceProvider.overrideWithValue(_Api()),
        connectivityProvider.overrideWithValue(_Online()),
        tasksRepositoryProvider.overrideWithValue(_Tasks()),
        moodRepositoryProvider.overrideWithValue(mood),
        interactionRepositoryProvider.overrideWithValue(_Log()),
        ampmPreferenceProvider.overrideWith((_) async => const {}),
      ]),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '저녁엔 헬스 다녀왔고 회의 준비 좀 힘들다');
    await tester.tap(find.text('정리하기'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('2개 기록'));
    await tester.tap(find.text('2개 기록'), warnIfMissed: false);
    await tester.pump();
    mood.gate.complete();
    await tester.pumpAndSettle();

    expect(mood.saved, [2]);
    expect(find.byType(DiarySheet), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('첫 저장도 배운 오전/오후 선호가 읽힐 때까지 기다렸다가 쓴다', (tester) async {
    final calendar = _Calendar();
    final pref = Completer<Map<int, String>>();
    await tester.pumpWidget(
      sheetApp([
        apiServiceProvider.overrideWithValue(_MeetingApi()),
        connectivityProvider.overrideWithValue(_Online()),
        tasksRepositoryProvider.overrideWithValue(_Tasks()),
        moodRepositoryProvider.overrideWithValue(_Mood()),
        interactionRepositoryProvider.overrideWithValue(_Log()),
        calendarRepositoryProvider.overrideWithValue(calendar),
        ampmPreferenceProvider.overrideWith((_) => pref.future),
      ]),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '내일 9시에 회의 있음');
    await tester.tap(find.text('정리하기'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('1개 기록'));
    await tester.pump();
    expect(calendar.times, isEmpty, reason: '선호를 읽기 전에는 저장하지 않는다');
    pref.complete(const {9: 'pm'});
    await tester.pumpAndSettle();

    expect(calendar.times, ['21:00']);
  });
}

class _SlowMood extends _Mood {
  final gate = Completer<void>();

  @override
  Future<int> insertMood(int level, {String? note}) async {
    await gate.future;
    return super.insertMood(level, note: note);
  }
}

/// 시각의 오전/오후를 규칙으로 고른 일정 하나를 돌려주는 서버.
class _MeetingApi extends ApiService {
  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => {
    'success': true,
    'functions_called': [
      {
        'name': 'add_calendar',
        'arguments': {
          'title': '회의',
          'date': '2099-10-15',
          'time': '09:00',
          'ampm_inferred': 1,
        },
      },
    ],
  };
}

class _Calendar extends CalendarRepository {
  final times = <String?>[];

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
    times.add(time);
    return 1;
  }
}

// 하루 한 줄 일기 시트 — 정리하기 → 체크 목록 → 고른 것만 기록하고 원문을 기기 기록에 남긴다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/features/diary/widgets/diary_sheet.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/mood/data/mood_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ApiService {
  String? mode;

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    this.mode = mode;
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
  testWidgets('정리하기 → 두 줄 → 기분만 남기고 기록', (tester) async {
    final api = _Api(), tasks = _Tasks(), mood = _Mood(), log = _Log();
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
}

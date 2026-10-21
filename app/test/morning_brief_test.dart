// 아침 브리핑·저녁 한 줄 기록 — 문장은 기기 데이터 모양대로, 예약은 고정 id 로 앞의
// 것을 대신한다(가짜 플랫폼 채널 + 인메모리 DB).
import 'dart:ui' show Locale;

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/nudge/data/morning_brief.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ko = lookupAppLocalizations(const Locale('ko'));
  final en = lookupAppLocalizations(const Locale('en'));

  group('문장', () {
    test('일정·할 일·예산이 모두 있으면 셋을 잇는다', () {
      expect(
        MorningBrief.text(
          ko,
          const MorningBriefData(events: 3, tasks: 2, budgetLeftPercent: 72),
        ),
        '오늘 일정 3개 · 할 일 2개 · 이번 달 예산 72% 남음',
      );
    });

    test('없는 것은 빼고, 예산을 넘겼으면 그렇게 말한다', () {
      expect(MorningBrief.text(ko, const MorningBriefData(tasks: 1)), '할 일 1개');
      expect(
        MorningBrief.text(
          ko,
          const MorningBriefData(events: 1, budgetLeftPercent: -8),
        ),
        '오늘 일정 1개 · 이번 달 예산을 넘었어요',
      );
    });

    test('아무것도 없어도 짧은 한 줄은 보낸다', () {
      expect(
        MorningBrief.text(ko, const MorningBriefData()),
        '오늘은 비어 있어요. 하나 적어 볼까요?',
      );
      expect(
        MorningBrief.text(en, const MorningBriefData()),
        'Nothing planned today. Want to add one?',
      );
    });

    test('영어는 단수·복수를 가린다', () {
      expect(
        MorningBrief.text(en, const MorningBriefData(events: 1, tasks: 2)),
        '1 event today · 2 tasks',
      );
    });
  });

  group('시각', () {
    test('오늘 아직 안 지났으면 오늘, 지났으면 내일', () {
      final morning = DateTime(2026, 10, 21, 7, 30);
      expect(nextOccurrence(morning, 8, 0), DateTime(2026, 10, 21, 8));
      final evening = DateTime(2026, 10, 21, 22, 0);
      expect(nextOccurrence(evening, 8, 0), DateTime(2026, 10, 22, 8));
      expect(
        nextOccurrence(DateTime(2026, 10, 21, 8), 8, 0),
        DateTime(2026, 10, 22, 8),
      );
    });

    test("'HH:mm' 이 깨졌으면 기본값", () {
      expect(parseHhmm('21:30', fallback: '08:00'), (21, 30));
      expect(parseHhmm('25:00', fallback: '08:00'), (8, 0));
      expect(parseHhmm('abc', fallback: '08:00'), (8, 0));
    });
  });

  group('재료·예약', () {
    late List<MethodCall> calls;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.resetForTest();
      calls = [];
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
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
      debugDefaultTargetPlatformOverride = null;
    });

    List<Map<Object?, Object?>> scheduled() => [
      for (final c in calls.where((c) => c.method == 'zonedSchedule'))
        c.arguments as Map<Object?, Object?>,
    ];

    List<int> cancelled() => [
      for (final c in calls.where((c) => c.method == 'cancel'))
        (c.arguments as Map<Object?, Object?>)['id'] as int,
    ];

    List<String> actionIds(Map<Object?, Object?> args) {
      final specifics = args['platformSpecifics'] as Map<Object?, Object?>;
      return [
        for (final a in (specifics['actions'] as List<Object?>?) ?? const [])
          (a as Map<Object?, Object?>)['id'] as String,
      ];
    }

    // 예약은 미래 시각이어야 하므로 먼 날짜를 '지금'으로 둔다.
    final now = DateTime(2030, 1, 1, 7, 0);
    final day = DateTime(2030, 1, 1);

    Future<void> seedDay() async {
      final db = await DatabaseHelper.database;
      for (final t in ['회의', '치과', '저녁 약속']) {
        await db.insert('calendar', {
          'title': t,
          'date': '2030-01-01',
          'created_at': 'x',
        });
      }
      await db.insert('calendar', {
        'title': '다음 날',
        'date': '2030-01-02',
        'created_at': 'x',
      });
      final goal = await GoalsRepository().insertGoal(
        title: '영어',
        type: 'habit',
      );
      final gone = await GoalsRepository().insertGoal(
        title: '포기',
        type: 'habit',
      );
      await GoalsRepository().abandonGoal(gone);
      for (final (g, done) in [(goal, 0), (goal, 0), (goal, 1), (gone, 0)]) {
        await db.insert('tasks', {
          'goal_id': g,
          'title': 't',
          'scheduled_date': '2030-01-01',
          'is_done': done,
        });
      }
      final money = ExpensesRepository();
      await money.upsertOverallBudget(500000);
      await money.insertExpense(amount: 100000, date: '2030-01-03');
      await money.insertExpense(amount: 40000, date: '2030-01-10');
      await money.insertExpense(amount: 99999, date: '2029-12-31');
    }

    test('그날의 일정·열린 할 일(포기 목표 제외)·그달 예산 남은 비율을 읽는다', () async {
      await seedDay();
      final d = await MorningBrief.load(day);
      expect(d.events, 3);
      expect(d.tasks, 2);
      expect(d.budgetLeftPercent, 72);
    });

    test('예산이 없으면 비율도 없다', () async {
      final d = await MorningBrief.load(day);
      expect(d.isEmpty, isTrue);
    });

    test('아침 브리핑은 고정 id 로 다음 아침에 걸고, 다시 걸면 앞의 것을 대신한다', () async {
      await seedDay();
      await MorningBrief.schedule(now: now);
      await MorningBrief.schedule(now: now.add(const Duration(hours: 2)));

      final s = scheduled();
      expect(s, hasLength(2));
      expect(s.map((a) => a['id']).toSet(), {MorningBrief.notificationId});
      expect(cancelled(), [
        MorningBrief.notificationId,
        MorningBrief.notificationId,
      ]);
      expect(s.first['title'], '좋은 아침이에요');
      expect(s.first['body'], '오늘 일정 3개 · 할 일 2개 · 이번 달 예산 72% 남음');
      expect(
        DateTime.parse(
          s.first['scheduledDateTimeISO8601'] as String,
        ).isAtSameMomentAs(DateTime(2030, 1, 1, 8)),
        isTrue,
      );
      // 09:00 에 다시 걸면 다음 날 아침 것이다(그날 일정 1개).
      expect(
        DateTime.parse(
          s.last['scheduledDateTimeISO8601'] as String,
        ).isAtSameMomentAs(DateTime(2030, 1, 2, 8)),
        isTrue,
      );
      expect(s.last['body'], startsWith('오늘 일정 1개'));
      expect(s.first.containsKey('matchDateTimeComponents'), isFalse);
      expect(actionIds(s.first), ['open_calendar', 'quick_entry']);
    });

    test('설정 시각을 따르고, 꺼져 있으면 걸린 것을 내리기만 한다', () async {
      await DailyBriefSettings().setMorningTime('06:30');
      await MorningBrief.schedule(now: now);
      expect(
        DateTime.parse(
          scheduled().single['scheduledDateTimeISO8601'] as String,
        ).isAtSameMomentAs(DateTime(2030, 1, 2, 6, 30)),
        isTrue,
      );

      calls.clear();
      await DailyBriefSettings().setMorningEnabled(false);
      await MorningBrief.schedule(now: now);
      expect(scheduled(), isEmpty);
      expect(cancelled(), [MorningBrief.notificationId]);
    });

    test('저녁 묻기는 매일 반복으로 한 번 걸고, 답장 입력과 [간편 입력] 버튼을 단다', () async {
      await EveningPrompt.schedule(now: now);
      final args = scheduled().single;
      expect(args['id'], EveningPrompt.notificationId);
      expect(args['body'], '오늘 쓴 돈이나 한 일, 한 줄로 알려 주세요');
      expect(args['matchDateTimeComponents'], DateTimeComponents.time.index);
      expect(
        DateTime.parse(
          args['scheduledDateTimeISO8601'] as String,
        ).isAtSameMomentAs(DateTime(2030, 1, 1, 21)),
        isTrue,
      );
      expect(actionIds(args), ['reply', 'quick_entry']);
      final specifics = args['platformSpecifics'] as Map<Object?, Object?>;
      final reply =
          (specifics['actions'] as List<Object?>).first
              as Map<Object?, Object?>;
      expect(reply['inputs'], isNotEmpty, reason: '알림에서 바로 답을 친다');
      expect(reply['showsUserInterface'], isFalse);
    });

    test('둘 다 끄면 걸린 것만 내린다', () async {
      await DailyBriefSettings().setMorningEnabled(false);
      await DailyBriefSettings().setEveningEnabled(false);
      await scheduleDailyBriefs(now: now);
      expect(scheduled(), isEmpty);
      expect(cancelled(), [
        MorningBrief.notificationId,
        EveningPrompt.notificationId,
      ]);
    });
  });
}

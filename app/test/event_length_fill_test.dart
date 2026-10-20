// 시작 시각만 말한 일정의 끝을 평소 길이로 채우기 — 디스패처·결과 문구·고치기 칩·오전/오후 정정.
//
// 채우는 것은 끝 시각뿐이다. 문장에 없던 시작 시각·날짜는 만들지 않는다(비교 실험은 지어낸
// 시각을 할루시네이션으로 센다).
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/data/ampm_correction.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/function_dispatcher.dart';
import 'package:daily_app/features/input/data/input_result_summary.dart';
import 'package:daily_app/features/input/data/record_correction.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];
  final ends = <(int, String?)>[];
  final times = <(int, String?)>[];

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
    inserted.add({
      'title': title,
      'date': date,
      'time': time,
      'end_time': endTime,
      'repeat': repeat,
    });
    return inserted.length;
  }

  @override
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async => times.add((id, time));

  @override
  Future<void> setEndTime(int id, String? endTime) async =>
      ends.add((id, endTime));

  @override
  Future<List<Map<String, dynamic>>> getRecurringTemplates() async => const [];
}

class _Interactions extends InteractionRepository {
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;
}

/// 배운 길이: '회의' 60분, '헬스' 90분.
int? _usual(String title) => title.endsWith('회의')
    ? 60
    : title == '헬스'
    ? 90
    : null;

void main() {
  late _Calendar calendar;
  late WidgetRef ref;

  Future<void> boot(WidgetTester tester) async {
    calendar = _Calendar();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [calendarRepositoryProvider.overrideWithValue(calendar)],
        child: Consumer(
          builder: (_, r, _) {
            ref = r;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  FunctionDispatcher make({int? Function(String)? usual = _usual}) =>
      FunctionDispatcher(
        ref,
        alarmDefaultLabel: '알람',
        usualEventMinutes: usual,
        expandRecurrence: () async {},
      );

  group('디스패처', () {
    testWidgets('시작 시각만 있으면 평소 길이만큼 끝을 채우고 그렇게 했다고 남긴다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {
        'title': '팀 회의',
        'date': '2026-10-21',
        'time': '15:00',
      });
      expect(calendar.inserted.single['end_time'], '16:00');
      expect(calendar.inserted.single['time'], '15:00');
      final r = d.applied.single;
      expect(r.endTime, '16:00');
      expect(r.usualMinutes, 60);
    });

    testWidgets('시작 시각이 없으면 아무 시각도 만들지 않는다(날짜도 문장 그대로)', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {'title': '팀 회의', 'date': '2026-10-21'});
      await d.apply('add_calendar', {'title': '헬스'});
      for (final row in calendar.inserted) {
        expect(row['time'], isNull);
        expect(row['end_time'], isNull);
      }
      expect(calendar.inserted.first['date'], '2026-10-21');
      expect(
        calendar.inserted.last['date'],
        todayYmd(),
        reason: '날짜 없는 일정은 예전처럼 오늘 — 이 기능이 바꾸지 않는다',
      );
      expect(d.applied.every((r) => r.usualMinutes == null), isTrue);
    });

    testWidgets('문장이 준 끝·반복 일정·모르는 제목·자정 넘김은 그대로 둔다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {
        'title': '팀 회의',
        'time': '15:00',
        'end_time': '15:30',
      });
      await d.apply('add_calendar', {
        'title': '팀 회의',
        'date': '2026-10-19',
        'time': '09:00',
        'repeat': 'weekly',
      });
      await d.apply('add_calendar', {'title': '치과', 'time': '11:00'});
      await d.apply('add_calendar', {'title': '헬스', 'time': '23:00'});
      expect(calendar.inserted.map((r) => r['end_time']), [
        '15:30',
        null,
        null,
        null,
      ]);
      expect(d.applied.every((r) => r.usualMinutes == null), isTrue);
    });

    testWidgets('학습을 끄면(길이를 넘기지 않으면) 예전과 같다', (tester) async {
      await boot(tester);
      final d = make(usual: null);
      await d.apply('add_calendar', {'title': '팀 회의', 'time': '15:00'});
      expect(calendar.inserted.single['end_time'], isNull);
      expect(d.applied.single.usualMinutes, isNull);
    });

    testWidgets('오전/오후를 규칙이 고른 시각이면 정정 대상에 끝도 함께 담는다', (tester) async {
      await boot(tester);
      final d = make();
      await d.apply('add_calendar', {
        'title': '헬스',
        'time': '19:00',
        'ampm_inferred': 1,
      });
      expect(d.ambiguousTimes.single.endTime, '20:30');
    });
  });

  group('결과 문구', () {
    final l = lookupAppLocalizations(const Locale('ko'));
    final now = DateTime(2026, 10, 20, 9);

    AppliedRecord event(String title, int? usual, {String time = '15:00'}) =>
        AppliedRecord(
          kind: 'calendar',
          id: 1,
          title: title,
          date: '2026-10-21',
          time: time,
          endTime: usual == null ? null : '16:00',
          usualMinutes: usual,
        );

    test('평소처럼 넣은 길이를 말한다', () {
      expect(
        summarizeApplied([event('팀 회의', 60)], l, korean: true, now: now),
        '내일 오후 3:00 팀 회의 일정을 평소처럼 1시간으로 넣었어요',
      );
      expect(
        summarizeApplied(
          [event('헬스', 90, time: '07:00')],
          l,
          korean: true,
          now: now,
        ),
        '내일 오전 7:00 헬스 일정을 평소처럼 1시간 30분으로 넣었어요',
      );
      expect(
        summarizeApplied([event('치과', null)], l, korean: true, now: now),
        '내일 오후 3:00 치과 일정을 넣었어요',
      );
    });

    test('여러 건이면 목록에서 짧게', () {
      expect(
        summarizeApplied(
          [event('팀 회의', 45), event('치과', null)],
          l,
          korean: true,
          now: now,
        ),
        contains('내일 오후 3:00 팀 회의 (평소처럼 45분)'),
      );
    });

    test('영어', () {
      final en = lookupAppLocalizations(const Locale('en'));
      expect(
        summarizeApplied([event('Standup', 60)], en, korean: false, now: now),
        'Added Standup tomorrow 3:00 PM, 1 hr as usual',
      );
    });
  });

  group('고치기 칩과 정정', () {
    final today = DateTime(2026, 10, 20);

    AppliedRecord event({String? date, int? usual = 60}) => AppliedRecord(
      kind: 'calendar',
      id: 4,
      title: '팀 회의',
      date: date ?? ymd(today),
      time: '15:00',
      endTime: usual == null ? null : '16:00',
      usualMinutes: usual,
    );

    test('평소 길이로 채운 일정에만 [끝 시각 빼기] — 날짜를 말한 문장에도', () {
      final fix = QuickFix.from([event()], '3시 팀 회의', today: today)!;
      expect(fix.clearEnd, isTrue);
      expect(fix.moveDay, isTrue);
      final dated = QuickFix.from(
        [event(date: '2026-10-21')],
        '내일 3시 팀 회의',
        today: today,
      )!;
      expect(dated.clearEnd, isTrue);
      expect(dated.moveDay, isFalse);
      expect(
        QuickFix.from(
          [event(date: '2026-10-21', usual: null)],
          '내일 3시 팀 회의',
          today: today,
        ),
        isNull,
      );
    });

    test('[끝 시각 빼기]는 그 행의 끝만 지우고, 칩이 남지 않는다', () async {
      final cal = _Calendar();
      final service = RecordCorrectionService(
        calendar: cal,
        expenses: ExpensesRepository(),
      );
      final fix = QuickFix.from(
        [event(date: '2026-10-21')],
        '내일 3시 팀 회의',
        today: today,
      )!;
      final next = await service.clearEnd(fix.record);
      expect(cal.ends.single, (4, null));
      expect(next.endTime, isNull);
      expect(next.usualMinutes, isNull);
      expect(next.time, '15:00', reason: '시작 시각은 그대로');
      expect(fix.withRecord(next).isEmpty, isTrue);
    });

    test('오전/오후를 뒤집으면 끝도 같은 길이로 옮긴다', () async {
      final cal = _Calendar();
      final service = AmpmCorrectionService(
        calendar: cal,
        interactions: _Interactions(),
      );
      final next = await service.flip(
        const AmbiguousTime(
          kind: 'calendar',
          id: 4,
          time: '19:00',
          label: '헬스',
          endTime: '20:30',
        ),
        inputText: '7시 헬스',
      );
      expect(cal.times.single, (4, '07:00'));
      expect(cal.ends.single, (4, '08:30'));
      expect(next.endTime, '08:30');

      final back = await service.flip(next, inputText: '7시 헬스');
      expect(back.time, '19:00');
      expect(back.endTime, '20:30');
    });

    test('뒤집은 끝이 자정을 넘기면 끝을 뺀다, 끝 없는 일정은 끝을 건드리지 않는다', () async {
      final cal = _Calendar();
      final service = AmpmCorrectionService(
        calendar: cal,
        interactions: _Interactions(),
      );
      await service.flip(
        const AmbiguousTime(
          kind: 'calendar',
          id: 4,
          time: '11:00',
          label: '회의',
          endTime: '13:30',
        ),
        inputText: '11시 회의',
      );
      expect(cal.ends.single, (4, null));
      await service.flip(
        const AmbiguousTime(
          kind: 'calendar',
          id: 5,
          time: '09:00',
          label: '회의',
        ),
        inputText: '9시 회의',
      );
      expect(cal.ends, hasLength(1));
    });
  });
}

// 일정 길이 배우기 — 제목별 중앙값(5분 단위), 세 번부터, 마지막 낱말 대체 키, 문장이 길이를
// 말했으면 채우지 않기, 끄기·초기화·채운 일정 빼기.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> _ev(String title, String time, String? end) => {
  'title': title,
  'time': time,
  'end_time': end,
};

void main() {
  group('배우기(순수)', () {
    test('키는 제목 전체(공백 정리·소문자)와 마지막 낱말', () {
      final k = eventLengthKeys('  팀   회의 ');
      expect(k.whole, '팀 회의');
      expect(k.last, '회의');
      expect(eventLengthKeys('Yoga').whole, 'yoga');
      expect(eventLengthKeys('헬스').last, '헬스');
    });

    test('세 번부터 배우고, 중앙값을 5분 단위로 반올림한다', () {
      expect(
        EventLengths.learn([
          _ev('헬스', '07:00', '08:30'),
          _ev('헬스', '19:00', '20:30'),
        ]).isEmpty,
        isTrue,
        reason: '두 번은 아직',
      );
      expect(
        EventLengths.learn([
          _ev('헬스', '07:00', '08:25'),
          _ev('헬스', '19:00', '20:32'),
          _ev('헬스', '06:30', '08:10'),
        ]).minutesFor('헬스'),
        90,
        reason: '85·92·100분의 중앙값 92 → 90',
      );
      expect(
        EventLengths.learn([
          _ev('회의', '09:00', '10:00'),
          _ev('회의', '09:00', '10:00'),
          _ev('회의', '09:00', '10:30'),
          _ev('회의', '09:00', '10:30'),
        ]).minutesFor('회의'),
        75,
        reason: '짝수 개면 가운데 둘의 평균',
      );
    });

    test('제목 전체가 먼저, 모르면 마지막 낱말로 찾는다', () {
      final lengths = EventLengths.learn([
        _ev('팀 회의', '10:00', '11:00'),
        _ev('주간 회의', '14:00', '15:00'),
        _ev('1:1 회의', '16:00', '16:30'),
        _ev('주간 회의', '14:00', '15:00'),
        _ev('주간 회의', '14:00', '14:50'),
      ]);
      expect(lengths.minutesFor('주간 회의'), 60);
      expect(lengths.minutesFor('기획 회의'), 60, reason: "'회의' 다섯 번의 중앙값");
      expect(lengths.minutesFor('회의'), 60);
      expect(lengths.minutesFor('치과'), isNull);
      expect(lengths.minutesFor('  '), isNull);
    });

    test('끝이 없거나, 시작보다 이르거나, 12시간을 넘는 칸은 배우지 않는다', () {
      final lengths = EventLengths.learn([
        _ev('스터디', '10:00', null),
        _ev('스터디', '10:00', '09:00'),
        _ev('스터디', '06:00', '19:00'),
        _ev('스터디', '10:00', '12:00'),
        _ev('스터디', '10:00', '12:00'),
      ]);
      expect(lengths.minutesFor('스터디'), isNull, reason: '쓸 수 있는 건 두 번뿐');
    });

    test('끝 시각은 같은 날 안에서만 — 자정을 넘기면 채우지 않는다', () {
      expect(hhmmPlus('09:00', 90), '10:30');
      expect(hhmmPlus('23:00', 55), '23:55');
      expect(hhmmPlus('23:30', 60), isNull);
      expect(hhmmPlus('9시', 60), isNull);
      expect(minutesBetween('15:00', '16:30'), 90);
      expect(minutesBetween('16:30', '15:00'), isNull);
    });

    test('문장이 길이나 끝을 말했으면 평소 길이를 쓰지 않는다', () {
      for (final s in ['3시 회의', '내일 오후 3시 30분 팀 회의', '7시 반 헬스', '세시 회의']) {
        expect(sentenceSaysLength(s), isFalse, reason: s);
      }
      for (final s in [
        '3시부터 5시까지 회의',
        '3시~5시 회의',
        '3시 2시간 회의',
        '두 시간 헬스 7시',
        '3시 30분 동안 통화',
        '30분 회의 3시',
        '5시까지 보고서',
        '토요일 종일 워크숍 9시',
      ]) {
        expect(sentenceSaysLength(s), isTrue, reason: s);
      }
    });
  });

  group('기기 기록에서 배우기', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    const learning = EventDurationLearning();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.resetForTest();
    });

    Future<int> event(
      String title,
      String time,
      String? end, {
      String createdAt = '2026-10-01T09:00:00',
    }) async => (await DatabaseHelper.database).insert('calendar', {
      'title': title,
      'date': '2026-10-01',
      'time': time,
      'end_time': end,
      'created_at': createdAt,
    });

    Future<void> seed() async {
      for (final (start, end) in [
        ('09:00', '10:00'),
        ('13:00', '14:00'),
        ('16:00', '17:00'),
      ]) {
        await event('팀 회의', start, end);
      }
      for (final (start, end) in [
        ('07:00', '08:30'),
        ('08:00', '09:30'),
        ('19:00', '20:30'),
      ]) {
        await event('헬스', start, end);
      }
    }

    test('배운 것: 회의는 보통 1시간, 헬스는 1시간 30분', () async {
      await seed();
      final l = lookupAppLocalizations(const Locale('ko'));
      final facts = (await learning.facts(l)).map((f) => f.text).toList();
      expect(facts, contains('팀 회의는 보통 1시간'));
      expect(facts, contains('헬스는 보통 1시간 30분'));
      expect(
        facts,
        isNot(contains('회의는 보통 1시간')),
        reason: "'팀 회의'와 같은 말은 한 번만",
      );
      expect(
        facts.where((f) => f.startsWith('헬스')),
        hasLength(1),
        reason: '한 낱말 제목은 한 번만',
      );
    });

    test('여러 제목을 합친 낱말 길이가 다르면 따로 보인다', () async {
      await seed();
      for (final title in ['주간 회의', '주간 회의', '임원 회의', '임원 회의']) {
        await event(title, '10:00', '10:30');
      }
      final l = lookupAppLocalizations(const Locale('ko'));
      final facts = (await learning.facts(l)).map((f) => f.text).toList();
      expect(facts, contains('팀 회의는 보통 1시간'));
      expect(facts, contains('회의는 보통 30분'));
    });

    test('끄면 끝 시각을 채우지 않는다, 문장이 길이를 말해도', () async {
      await seed();
      expect((await learning.forSentence('3시 팀 회의'))!.minutesFor('팀 회의'), 60);
      expect(await learning.forSentence('3시부터 5시까지 팀 회의'), isNull);
      await learning.setEnabled(false);
      expect(await learning.forSentence('3시 팀 회의'), isNull);
    });

    test('초기화 뒤 기록만 보고, 평소 길이로 채운 일정은 배우지 않는다', () async {
      await seed();
      await LearningPrefs.markReset(
        EventDurationLearning.sourceId,
        now: DateTime(2026, 10, 2),
      );
      expect((await learning.learned()).isEmpty, isTrue);

      final ids = [
        for (var i = 0; i < 3; i++)
          await event('요가', '07:00', '08:00', createdAt: '2026-10-05T09:00:00'),
      ];
      expect((await learning.learned()).minutesFor('요가'), 60);
      await learning.noteFilled([
        AppliedRecord(
          kind: 'calendar',
          id: ids.last,
          time: '07:00',
          endTime: '08:00',
          usualMinutes: 60,
        ),
        const AppliedRecord(kind: 'calendar', id: 999, time: '07:00'),
      ]);
      expect(
        (await learning.learned()).minutesFor('요가'),
        isNull,
        reason: '스스로 채운 끝은 학습 재료가 아니다(남은 건 두 번)',
      );
      await learning.reset();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('learning.event_duration.filled'), isNull);
    });
  });
}

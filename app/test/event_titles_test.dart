// 자주 쓰는 일정 제목 배우기 — 두 번부터, 많이 쓴 순(같으면 최근 순), 여덟 개까지, 공백·대소문자
// 무시, 초기화 뒤 기록만, 끄면 비어 있음, 배운 것 한 줄.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> _row(String title, {int day = 1, int hour = 9}) => {
  'title': title,
  'created_at': DateTime(2026, 10, day, hour).toIso8601String(),
};

void main() {
  group('순위(순수)', () {
    test('두 번 이상 쓴 제목만, 많이 쓴 순, 같으면 최근에 만든 순', () {
      final titles = rankEventTitles([
        _row('치과', day: 1),
        _row('팀 회의', day: 2),
        _row('헬스', day: 3),
        _row('팀 회의', day: 4),
        _row('헬스', day: 5),
        _row('팀 회의', day: 6),
        _row('치과', day: 7),
        _row('독서 모임', day: 8),
      ]);
      expect(titles, ['팀 회의', '치과', '헬스']);
    });

    test('공백을 모으고 대소문자를 무시해 묶되, 보이는 글은 가장 최근 것', () {
      expect(
        rankEventTitles([
          _row('  팀   회의', day: 1),
          _row('팀 회의 ', day: 2),
          _row('gym', day: 3),
          _row('Gym', day: 4),
          _row('', day: 5),
          _row('   ', day: 6),
        ]),
        ['Gym', '팀 회의'],
      );
    });

    test('여덟 개까지만', () {
      final rows = [
        for (var i = 0; i < 10; i++)
          for (var n = 0; n <= i; n++) _row('일정 $i', day: 1 + n),
      ];
      final titles = rankEventTitles(rows);
      expect(titles, hasLength(8));
      expect(titles.first, '일정 9', reason: '열 번 쓴 것이 맨 앞');
      expect(titles, isNot(contains('일정 0')), reason: '한 번 쓴 것은 빠진다');
      expect(titles, isNot(contains('일정 1')), reason: '아홉째·열째는 자른다');
    });

    test('초기화 시각 뒤에 만든 행만 센다', () {
      final rows = [
        _row('헬스', day: 1),
        _row('헬스', day: 2),
        _row('헬스', day: 9),
        _row('치과', day: 9),
        _row('치과', day: 10),
        {'title': '요가', 'created_at': null},
        {'title': '요가', 'created_at': 'not a date'},
      ];
      expect(rankEventTitles(rows), ['헬스', '치과', '요가']);
      expect(rankEventTitles(rows, since: DateTime(2026, 10, 8)), ['치과']);
    });
  });

  group('기기 기록에서 배우기', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    const learning = EventTitlesLearning();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.resetForTest();
    });

    Future<void> event(
      String title, {
      String createdAt = '2026-10-01T09:00:00',
    }) async {
      await (await DatabaseHelper.database).insert('calendar', {
        'title': title,
        'date': '2026-10-01',
        'created_at': createdAt,
      });
    }

    test('배운 것: 자주 쓰는 일정 한 줄, 없으면 비어 있다', () async {
      final l = lookupAppLocalizations(const Locale('ko'));
      expect(await learning.facts(l), isEmpty);
      for (final t in ['팀 회의', '헬스', '팀 회의', '치과', '헬스', '치과', '세미나']) {
        await event(t);
      }
      final facts = await learning.facts(l);
      expect(facts.single.text, '자주 쓰는 일정: 팀 회의 · 헬스 · 치과');
      expect(await learning.frequent(), ['팀 회의', '헬스', '치과']);
    });

    test('초기화하면 그 뒤에 만든 일정만 보고, 끄면 보여 줄 제목이 없다', () async {
      for (final t in ['헬스', '헬스']) {
        await event(t);
      }
      expect(await learning.frequent(), ['헬스']);
      await LearningPrefs.markReset(
        EventTitlesLearning.sourceId,
        now: DateTime(2026, 10, 2),
      );
      expect(await learning.learned(), isEmpty);
      for (final t in ['치과', '치과']) {
        await event(t, createdAt: '2026-10-05T09:00:00');
      }
      expect(await learning.frequent(), ['치과']);
      await learning.setEnabled(false);
      expect(await learning.frequent(), isEmpty);
      expect(await learning.learned(), ['치과'], reason: '배운 것 화면은 그대로 보인다');
    });
  });
}

// 함께 적는 기록 — 같은 날(쓴 날·기록한 날) 2시간 안에 같이 적은 둘·셋이 30일 안의 서로 다른
// 날 세 번이면 묶음 후보(최대 3개, 같이 적은 날이 많은 순 → 최근 순). 금액은 그 지출에 가장
// 자주 쓴 금액, 이름은 같이 적은 시각의 때. 거절·이미 둔 묶음은 다시 묻지 않고, 묶음은 오늘
// 날짜로 한 번에 적으며(하나라도 실패하면 모두 지운다), 초기화해도 둔 묶음은 남는다.
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/routines.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _today = DateTime(2026, 10, 21);

String _ago(int days) {
  final d = DateTime(_today.year, _today.month, _today.day - days);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// [days] 일 전 [time] 에 그날 날짜로 적은 지출. [createdAgo] 를 주면 그날 기록한 것.
Map<String, Object?> _row(
  String? category,
  String? merchant,
  int amount,
  int days,
  String? time, {
  int? createdAgo,
}) => {
  'category': category,
  'note': merchant,
  'amount': amount,
  'date': _ago(days),
  'created_at': time == null ? null : '${_ago(createdAgo ?? days)}T$time:00',
};

List<Map<String, Object?>> _subwayCoffee(List<int> days, {String at = '08'}) =>
    [
      for (final d in days) ...[
        _row('교통', '지하철', 1450, d, '$at:10'),
        _row('카페', '스타벅스', 4500, d, '$at:40'),
      ],
    ];

List<String?> _names(RoutineCandidate c) => [
  for (final i in c.items) i.merchant ?? i.category,
];

class _Repo extends ExpensesRepository {
  _Repo([this.rows = const []]);

  List<Map<String, Object?>> rows;
  final sinceAsked = <String>[];
  final inserted = <Map<String, Object?>>[];
  final deleted = <int>[];

  /// 이 번째 기록에서 실패한다(1부터).
  int? failAt;

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async {
    sinceAsked.add(since);
    return income ? const [] : rows;
  }

  @override
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async {
    if (failAt == inserted.length + 1) throw StateError('disk full');
    inserted.add({
      'amount': amount,
      'category': category,
      'merchant': merchant,
      'date': date,
    });
    return 100 + inserted.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deleted.add(id);
}

Future<AppLocalizations> _ko() =>
    AppLocalizations.delegate.load(const Locale('ko'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('찾기(순수)', () {
    test('같은 날 2시간 안에 같이 적은 둘이 사흘이면 후보 — 먼저 적는 것부터, 가장 자주 쓴 금액', () async {
      final found = detectRoutines([
        ..._subwayCoffee([7, 5, 1]),
        // 혼자 적은 날의 다른 금액은 보통 금액을 바꾸지 못한다.
        _row('카페', '스타벅스', 5000, 3, '15:00'),
      ], today: _today);
      expect(found, hasLength(1));
      final c = found.single;
      expect(_names(c), ['지하철', '스타벅스']);
      expect([for (final i in c.items) i.amount], [1450, 4500]);
      expect(c.days, 3);
      expect(c.slot, DaySlot.morning);
      expect(c.lastAt, DateTime(2026, 10, 20, 8, 10));
      final l = await _ko();
      expect(
        l.routineOffer(c.slot.name, routineItemsPhrase(l, c.items)),
        '아침마다 지하철 1,450원과 스타벅스 4,500원을 같이 적으시네요. 한 번에 적는 묶음으로 둘까요?',
      );
    });

    test('금액이 날마다 달라도 같은 지출이다 — 금액은 가장 자주 쓴 것', () {
      final found = detectRoutines([
        _row('교통', '지하철', 1450, 7, '08:10'),
        _row('카페', '스타벅스', 4500, 7, '08:40'),
        _row('교통', '지하철', 1550, 5, '08:10'),
        _row('카페', '스타벅스', 6000, 5, '08:40'),
        _row('교통', '지하철', 1450, 1, '08:10'),
        _row('카페', '스타벅스', 6000, 1, '08:40'),
      ], today: _today);
      expect([for (final i in found.single.items) i.amount], [1450, 6000]);
    });

    test('사용처는 띄어쓰기·대소문자를 가리지 않고, 가장 최근 표기로 보인다', () {
      final found = detectRoutines([
        _row('카페', 'Starbucks 강남', 4500, 7, '08:40'),
        _row('교통', '지하철', 1450, 7, '08:10'),
        _row('카페', 'starbucks강남', 4500, 5, '08:40'),
        _row('교통', '지하철', 1450, 5, '08:10'),
        _row('카페', 'STARBUCKS 강남', 4500, 1, '08:40'),
        _row('교통', '지하철', 1450, 1, '08:10'),
      ], today: _today);
      expect(_names(found.single), ['지하철', 'STARBUCKS 강남']);
    });

    test('2시간을 넘기면 같이 적은 것이 아니다(딱 2시간은 같이)', () {
      List<Map<String, Object?>> rows(String second) => [
        for (final d in [7, 5, 1]) ...[
          _row('교통', '지하철', 1450, d, '08:00'),
          _row('식비', '점심', 9000, d, second),
        ],
      ];
      expect(detectRoutines(rows('10:01'), today: _today), isEmpty);
      expect(detectRoutines(rows('10:00'), today: _today), hasLength(1));
    });

    test('같은 날이어야 한다 — 자정을 넘기거나, 다른 날 것을 몰아 적은 것은 같이가 아니다', () {
      // 23:30 과 다음 날 00:20 — 50분 차이지만 다른 날.
      final midnight = [
        for (final d in [8, 6, 2]) ...[
          _row('식비', '야식', 15000, d, '23:30'),
          _row('편의점', 'GS25', 3000, d - 1, '00:20'),
        ],
      ];
      expect(detectRoutines(midnight, today: _today), isEmpty);
      // 같은 시각에 적었어도 쓴 날이 다르면(어제 것을 오늘 적음) 같이가 아니다.
      final lateEntry = [
        for (final d in [7, 5, 1]) ...[
          _row('교통', '지하철', 1450, d, '08:10'),
          _row('식비', '저녁', 12000, d + 1, '08:20', createdAgo: d),
        ],
      ];
      expect(detectRoutines(lateEntry, today: _today), isEmpty);
    });

    test('서로 다른 날 세 번부터 — 한 날에 두 번 같이 적어도 하루다', () {
      expect(detectRoutines(_subwayCoffee([5, 1]), today: _today), isEmpty);
      final twiceADay = [
        ..._subwayCoffee([5, 1]),
        ..._subwayCoffee([5], at: '18'),
      ];
      expect(detectRoutines(twiceADay, today: _today), isEmpty);
    });

    test('지난 30일(오늘 포함)만 본다', () {
      expect(
        detectRoutines(_subwayCoffee([29, 20, 10]), today: _today),
        hasLength(1),
      );
      expect(
        detectRoutines(_subwayCoffee([30, 20, 10]), today: _today),
        isEmpty,
        reason: '30일 전은 창 밖',
      );
      expect(
        detectRoutines(_subwayCoffee([0, 20, 10]), today: _today),
        hasLength(1),
        reason: '오늘 같이 적은 것도 센다',
      );
    });

    test('기록 시각이 없는 옛 행과 초기화 전 기록은 세지 않는다', () {
      final rows = [
        ..._subwayCoffee([7, 5]),
        _row('교통', '지하철', 1450, 1, null),
        _row('카페', '스타벅스', 4500, 1, null),
      ];
      expect(detectRoutines(rows, today: _today), isEmpty);
      expect(
        detectRoutines(
          _subwayCoffee([7, 5, 1]),
          today: _today,
          since: DateTime(2026, 10, 15),
        ),
        isEmpty,
      );
    });

    test('셋이 같은 날들에 함께였으면 셋 하나로 묻고, 더 자주 같이 적은 둘은 따로 앞에 둔다', () {
      final rows = [
        ..._subwayCoffee([9, 7, 5, 3, 1]),
        for (final d in [7, 5, 3]) _row('식비', '빵집', 3000, d, '09:30'),
      ];
      final found = detectRoutines(rows, today: _today);
      expect(
        [for (final c in found) _names(c)],
        [
          ['지하철', '스타벅스'],
          ['지하철', '스타벅스', '빵집'],
        ],
        reason: '닷새인 둘이 먼저, 사흘인 셋 다음 — 사흘뿐인 둘(빵집 짝)은 셋에 든다',
      );
      expect([for (final c in found) c.days], [5, 3]);
    });

    test('셋을 이은 문구는 "A, B과 C"', () async {
      final l = await _ko();
      expect(
        routineItemsPhrase(l, const [
          RoutineItem(category: '교통', merchant: '지하철', amount: 1450),
          RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
          RoutineItem(category: '식비', merchant: null, amount: 3000),
        ]),
        '지하철 1,450원, 스타벅스 4,500원과 식비 3,000원',
      );
    });

    test('최대 3개, 같이 적은 날이 많은 순 → 같으면 최근 순', () {
      final rows = [
        // 넷 — 나흘(가장 많다).
        for (final d in [12, 10, 8, 6]) ...[
          _row('교통', '버스', 1500, d, '07:00'),
          _row('편의점', '우유', 1800, d, '07:20'),
        ],
        // 사흘씩 셋 — 최근에 같이 적은 순.
        for (final d in [20, 18, 16]) ...[
          _row('식비', 'A', 1000, d, '12:00'),
          _row('카페', 'B', 2000, d, '12:30'),
        ],
        for (final d in [9, 7, 2]) ...[
          _row('식비', 'C', 1000, d, '19:00'),
          _row('카페', 'D', 2000, d, '19:30'),
        ],
        for (final d in [15, 13, 11]) ...[
          _row('식비', 'E', 1000, d, '15:00'),
          _row('카페', 'F', 2000, d, '15:30'),
        ],
      ];
      final found = detectRoutines(rows, today: _today);
      expect(
        [for (final c in found) _names(c)],
        [
          ['버스', '우유'],
          ['C', 'D'],
          ['E', 'F'],
        ],
      );
      expect(
        [for (final c in found) c.slot],
        [DaySlot.morning, DaySlot.evening, DaySlot.afternoon],
      );
    });

    test('거절한 묶음, 이미 둔 묶음과 그 안에 드는 묶음은 뺀다', () {
      final rows = [
        ..._subwayCoffee([9, 7, 5, 3, 1]),
        for (final d in [7, 5, 3]) _row('식비', '빵집', 3000, d, '09:30'),
      ];
      final pair = detectRoutines(rows, today: _today).first;
      expect(
        [
          for (final c in detectRoutines(
            rows,
            today: _today,
            dismissed: {pair.setKey},
          ))
            _names(c),
        ],
        [
          ['지하철', '스타벅스', '빵집'],
        ],
      );
      final saved = Routine(
        id: 'r1',
        slot: DaySlot.morning,
        items: const [
          RoutineItem(category: '교통', merchant: '지하철', amount: 1450),
          RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
          RoutineItem(category: '식비', merchant: '빵집', amount: 3000),
        ],
      );
      expect(
        detectRoutines(rows, today: _today, saved: [saved]),
        isEmpty,
        reason: '셋을 두면 그 안의 둘도 묻지 않는다',
      );
    });

    test('묶음 열쇠는 순서·금액·띄어쓰기를 가리지 않는다', () {
      const a = RoutineItem(category: '카페', merchant: '스타 벅스', amount: 4500);
      const b = RoutineItem(category: '교통', merchant: '지하철', amount: 1450);
      const c = RoutineItem(category: '카페', merchant: '스타벅스', amount: 6000);
      expect(routineSetKey([a.key, b.key]), routineSetKey([b.key, c.key]));
    });
  });

  group('묶음 저장소', () {
    const store = RoutineStore();
    Routine r(String id, {String? name}) => Routine(
      id: id,
      slot: DaySlot.morning,
      name: name,
      items: const [
        RoutineItem(category: '교통', merchant: '지하철', amount: 1450),
        RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
      ],
    );

    test('맨 앞에 두고, 풀면 있던 자리를 돌려주며, 그 자리에 되살린다', () async {
      await store.insert(r('a'));
      await store.insert(r('b'));
      expect([for (final x in await store.routines()) x.id], ['b', 'a']);
      expect(await store.remove('a'), 1);
      expect(await store.remove('nope'), -1);
      await store.insert(r('a'), index: 1);
      expect([for (final x in await store.routines()) x.id], ['b', 'a']);
    });

    test('이름 바꾸기 — 비우면 때로 지은 이름으로 돌아간다', () async {
      final l = await _ko();
      await store.insert(r('a'));
      expect((await store.routines()).single.displayName(l), '아침 묶음');
      await store.rename('a', '  출근길 ');
      expect((await store.routines()).single.displayName(l), '출근길');
      await store.rename('a', ' ');
      expect((await store.routines()).single.name, isNull);
      expect((await store.routines()).single.displayName(l), '아침 묶음');
    });

    test('저장한 꼴이 깨졌거나 지출이 하나뿐이면 버린다', () async {
      SharedPreferences.setMockInitialValues({
        RoutineStore.routinesKey:
            '[{"id":"x","s":"lunch","i":[{"c":"식비","m":null,"a":9000}]},'
            '{"id":"y","s":"evening","n":"퇴근","i":[{"c":"교통","m":"버스","a":1500},'
            '{"c":null,"m":"편의점","a":2000}]}]',
      });
      final list = await store.routines();
      expect(list.single.id, 'y');
      expect(list.single.name, '퇴근');
      expect(list.single.total, 3500);
      SharedPreferences.setMockInitialValues({
        RoutineStore.routinesKey: 'not json',
      });
      expect(await store.routines(), isEmpty);
    });
  });

  group('학습', () {
    late _Repo repo;
    late RoutinesLearning learning;

    setUp(() {
      repo = _Repo(_subwayCoffee([7, 5, 1]));
      learning = RoutinesLearning(
        repo,
        clock: () => DateTime(2026, 10, 21, 12),
      );
    });

    test('지난 30일을 묻고, 끄면 묻지도 띄우지도 않는다(둔 묶음은 남는다)', () async {
      expect(await learning.candidates(today: _today), hasLength(1));
      expect(repo.sinceAsked, ['2026-09-22']);
      await learning.store.insert(
        Routine(
          id: 'r1',
          slot: DaySlot.lunch,
          items: const [
            RoutineItem(category: '식비', merchant: '김밥', amount: 4000),
            RoutineItem(category: '카페', merchant: '커피', amount: 2000),
          ],
        ),
      );
      await learning.setEnabled(false);
      expect(await learning.candidates(today: _today), isEmpty);
      expect(await learning.routines(), isEmpty);
      await learning.setEnabled(true);
      expect(await learning.routines(), hasLength(1));
    });

    test('아니요 한 묶음은 다시 묻지 않고, 둔 묶음도 묻지 않는다', () async {
      final c = (await learning.candidates(today: _today)).single;
      await learning.store.dismiss(c.setKey);
      expect(await learning.candidates(today: _today), isEmpty);
      await learning.store.clearDismissed();
      await learning.store.insert(
        Routine(id: 'r1', slot: c.slot, items: c.items),
      );
      expect(await learning.candidates(today: _today), isEmpty);
    });

    test('배운 것 — 둔 묶음은 "아침 묶음: …", 같이 적어 온 것은 "아침마다 같이 적어요: …"', () async {
      final l = await _ko();
      expect((await learning.facts(l)).map((f) => f.text), [
        '아침마다 같이 적어요: 지하철 1,450원 + 스타벅스 4,500원',
      ]);
      final c = (await learning.candidates(today: _today)).single;
      await learning.store.insert(
        Routine(id: 'r1', slot: c.slot, items: c.items),
      );
      expect((await learning.facts(l)).map((f) => f.text), [
        '아침 묶음: 지하철 1,450원 + 스타벅스 4,500원',
      ]);
    });

    test('초기화는 거절을 잊고 지금부터 다시 보지만, 둔 묶음은 남긴다', () async {
      final c = (await learning.candidates(today: _today)).single;
      await learning.store.insert(
        Routine(id: 'r1', slot: c.slot, items: c.items),
      );
      await learning.store.dismiss('["x|y","z|w"]');
      await learning.reset();
      expect(await learning.store.dismissed(), isEmpty);
      expect(await learning.store.routines(), hasLength(1));
      expect(
        await LearningPrefs.since(RoutinesLearning.sourceId),
        DateTime(2026, 10, 21, 12),
      );
      await learning.store.remove('r1');
      expect(
        await learning.candidates(today: _today),
        isEmpty,
        reason: '초기화 전 기록으로는 다시 묻지 않는다',
      );
    });

    test('손으로 만드는 묶음의 이름은 그 지출을 적어 온 시각의 가운데 — 기록이 없으면 지금', () async {
      final items = [
        const RoutineItem(category: '교통', merchant: '지하철', amount: 1450),
        const RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
      ];
      expect(
        await learning.slotFor(items, now: DateTime(2026, 10, 21, 22)),
        DaySlot.morning,
      );
      expect(
        await learning.slotFor(const [
          RoutineItem(category: '식비', merchant: '처음', amount: 1000),
          RoutineItem(category: '식비', merchant: '보는', amount: 1000),
        ], now: DateTime(2026, 10, 21, 22)),
        DaySlot.night,
      );
    });
  });

  group('한 번에 적기', () {
    final routine = Routine(
      id: 'r1',
      slot: DaySlot.morning,
      items: const [
        RoutineItem(category: '교통', merchant: '지하철', amount: 1450),
        RoutineItem(category: '카페', merchant: '스타벅스', amount: 4500),
      ],
    );

    test('묶음 순서대로 오늘 날짜로 적고, 되돌리기 재료를 돌려준다', () async {
      final repo = _Repo();
      final records = await recordRoutine(repo, routine, today: _today);
      expect(repo.inserted, [
        {
          'amount': 1450.0,
          'category': '교통',
          'merchant': '지하철',
          'date': '2026-10-21',
        },
        {
          'amount': 4500.0,
          'category': '카페',
          'merchant': '스타벅스',
          'date': '2026-10-21',
        },
      ]);
      expect(
        [for (final r in records) (r.kind, r.id, r.amount)],
        [('expense', 101, 1450), ('expense', 102, 4500)],
      );
      expect(records.first.month, '2026-10');
    });

    test('하나라도 못 적으면 앞서 적은 것을 지우고 오류를 낸다', () async {
      final repo = _Repo()..failAt = 2;
      await expectLater(
        recordRoutine(repo, routine, today: _today),
        throwsStateError,
      );
      expect(repo.deleted, [101]);
    });
  });
}

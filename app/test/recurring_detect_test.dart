// 정기 지출·수입 감지(순수 함수) — 이어진 달, 날 ±3일, 금액 ±5%, 이미 있는 템플릿·거절.
import 'package:daily_app/features/recurrence/recurring_detect.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 10, 20);
  var nextId = 1;

  Map<String, dynamic> row(
    String date,
    num amount, {
    String? category = '구독',
    String? merchant,
    String? memo,
    int recurring = 0,
  }) => {
    'id': nextId++,
    'date': date,
    'amount': amount,
    'category': category,
    'merchant': merchant,
    'memo': memo,
    'is_recurring': recurring,
  };

  List<RecurringSeries> detect(
    List<Map<String, dynamic>> rows, {
    bool income = false,
    List<Map<String, dynamic>> templates = const [],
    List<RecurringSeries> dismissed = const [],
  }) => detectRecurringSeries(
    rows: rows,
    income: income,
    today: today,
    templates: templates,
    dismissed: dismissed,
  );

  test('석 달 이어진 같은 사용처·같은 금액은 반복이고, 날은 가장 흔한 날이다', () {
    final found = detect([
      row('2026-08-15', 13500, merchant: '넷플릭스'),
      row('2026-09-14', 13500, merchant: '넷플릭스'),
      row('2026-10-15', 13500, merchant: '넷플릭스'),
      row('2026-10-03', 4500, category: '카페', merchant: '스타벅스'),
    ]);
    final s = found.single;
    expect(s.name, '넷플릭스');
    expect(s.amount, 13500);
    expect(s.day, 15);
    expect(s.months, 3);
    expect(s.latestDate, '2026-10-15');
    expect(s.income, isFalse);
  });

  test('두 달뿐인 지출은 아직 반복이 아니다', () {
    expect(
      detect([
        row('2026-09-15', 13500, merchant: '넷플릭스'),
        row('2026-10-15', 13500, merchant: '넷플릭스'),
      ]),
      isEmpty,
    );
  });

  test('월급은 두 달이면 반복이다(급여로 적은 달도 같은 월급)', () {
    final found = detect(income: true, [
      row('2026-09-25', 3000000, category: '급여'),
      row('2026-10-24', 3000000, category: '월급'),
    ]);
    expect(found.single.category, '월급');
    expect(found.single.day, 24, reason: '같은 횟수면 최근 회차의 날');
    expect(
      detect(income: true, [
        row('2026-09-10', 200000, category: '용돈'),
        row('2026-10-10', 200000, category: '용돈'),
      ]),
      isEmpty,
      reason: '월급이 아닌 수입은 석 달',
    );
  });

  test('한 달이 비면 이어진 달이 아니다', () {
    expect(
      detect([
        row('2026-06-15', 13500, merchant: '넷플릭스'),
        row('2026-07-15', 13500, merchant: '넷플릭스'),
        row('2026-09-15', 13500, merchant: '넷플릭스'),
        row('2026-10-15', 13500, merchant: '넷플릭스'),
      ]),
      isEmpty,
    );
  });

  test('날이 ±3일을 넘게 흩어지면 반복이 아니다', () {
    expect(
      detect([
        row('2026-08-10', 13500, merchant: '넷플릭스'),
        row('2026-09-15', 13500, merchant: '넷플릭스'),
        row('2026-10-17', 13500, merchant: '넷플릭스'),
      ]),
      isEmpty,
      reason: '10일과 17일은 7일 차이',
    );
    expect(
      detect([
        row('2026-08-12', 13500, merchant: '넷플릭스'),
        row('2026-09-15', 13500, merchant: '넷플릭스'),
        row('2026-10-18', 13500, merchant: '넷플릭스'),
      ]),
      hasLength(1),
      reason: '12일~18일은 ±3일 안',
    );
  });

  test('금액이 서로 ±5% 안이어야 한다', () {
    expect(
      detect([
        row('2026-08-20', 52000, category: '통신'),
        row('2026-09-20', 54000, category: '통신'),
        row('2026-10-20', 54500, category: '통신'),
      ]).single.amount,
      54500,
    );
    expect(
      detect([
        row('2026-08-20', 50000, category: '통신'),
        row('2026-09-20', 54000, category: '통신'),
        row('2026-10-20', 54500, category: '통신'),
      ]),
      isEmpty,
      reason: '50,000 과 54,500 은 5% 넘게 다르다',
    );
  });

  test('한 달에 비슷한 돈이 여럿이면 자주 사는 것이지 매달 나가는 돈이 아니다', () {
    expect(
      detect([
        for (final m in ['08', '09', '10']) ...[
          row('2026-$m-05', 4500, category: '카페', merchant: '스타벅스'),
          row('2026-$m-06', 4700, category: '카페', merchant: '스타벅스'),
        ],
      ]),
      isEmpty,
    );
    expect(
      detect([
        for (final m in ['08', '09', '10']) ...[
          row('2026-$m-12', 9000, category: '식비'),
          row('2026-$m-13', 9000, category: '식비'),
        ],
      ]),
      isEmpty,
      reason: '사용처 없는 점심값도 마찬가지',
    );
  });

  test('끊긴 반복(최근 회차가 두 달 전)은 묻지 않고, 지난달까지면 묻는다', () {
    expect(
      detect([
        row('2026-06-15', 13500, merchant: '왓챠'),
        row('2026-07-15', 13500, merchant: '왓챠'),
        row('2026-08-15', 13500, merchant: '왓챠'),
      ]),
      isEmpty,
    );
    final found = detect([
      row('2026-07-15', 13500, merchant: '왓챠'),
      row('2026-08-15', 13500, merchant: '왓챠'),
      row('2026-09-15', 13500, merchant: '왓챠'),
    ]);
    expect(found.single.latestDate, '2026-09-15');
  });

  test('같은 분류·사용처의 반복 템플릿이 있으면 묻지 않는다', () {
    final rows = [
      row('2026-08-15', 13500, merchant: 'Netflix'),
      row('2026-09-15', 13500, merchant: 'Netflix'),
      row('2026-10-15', 13500, merchant: 'Netflix'),
    ];
    expect(
      detect(
        rows,
        templates: [
          row('2026-07-15', 17000, merchant: 'netflix ', recurring: 1),
        ],
      ),
      isEmpty,
      reason: '사용처가 같으면(대소문자·공백 무시) 금액이 바뀌었어도 같은 반복',
    );
    expect(
      detect(
        rows,
        templates: [row('2026-07-15', 10900, merchant: '유튜브', recurring: 1)],
      ),
      hasLength(1),
      reason: '다른 사용처의 템플릿은 상관없다',
    );
  });

  test("'아니요'로 거절한 반복은 다시 묻지 않는다", () {
    final rows = [
      row('2026-08-15', 13500, merchant: '넷플릭스'),
      row('2026-09-15', 13500, merchant: '넷플릭스'),
      row('2026-10-15', 13500, merchant: '넷플릭스'),
    ];
    final s = detect(rows).single;
    expect(detect(rows, dismissed: [s]), isEmpty);
  });

  test('사용처 없는 같은 분류의 두 구독은 금액으로 갈라 각각 묻는다', () {
    final found = detect([
      for (final m in ['08', '09', '10']) ...[
        row('2026-$m-05', 10900),
        row('2026-$m-15', 13500),
      ],
    ]);
    expect(found.map((s) => s.amount), unorderedEquals([10900, 13500]));
    expect(
      detect(
        [
          for (final m in ['08', '09', '10']) ...[
            row('2026-$m-05', 10900),
            row('2026-$m-15', 13500),
          ],
        ],
        dismissed: [found.firstWhere((s) => s.amount == 10900)],
      ).single.amount,
      13500,
      reason: '이름 없는 반복의 거절은 금액까지 같아야 한다',
    );
  });

  test('반복으로 이미 등록한 행·이름 없는 돈은 보지 않는다', () {
    expect(
      detect([
        row('2026-08-15', 13500, merchant: '넷플릭스', recurring: 1),
        row('2026-09-15', 13500, merchant: '넷플릭스', recurring: 1),
        row('2026-10-15', 13500, merchant: '넷플릭스', recurring: 1),
      ]),
      isEmpty,
    );
    expect(
      detect([
        row('2026-08-15', 13500, category: null),
        row('2026-09-15', 13500, category: null),
        row('2026-10-15', 13500, category: null),
      ]),
      isEmpty,
    );
  });

  test('수입은 메모가 이름이다', () {
    final found = detect(income: true, [
      row('2026-08-01', 500000, category: '부수입', memo: '과외'),
      row('2026-09-01', 500000, category: '부수입', memo: '과외'),
      row('2026-10-02', 500000, category: '부수입', memo: '과외'),
    ]);
    expect(found.single.name, '과외');
    expect(found.single.income, isTrue);
  });
}

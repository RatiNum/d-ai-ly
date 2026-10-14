// 하루 한 줄 일기 → 기록 후보. 서버 응답(가짜)과 기기 경로를 둘 다 본다.
import 'package:daily_app/features/diary/data/diary_plan.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const _diary = '점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 9시 회의 준비 좀 힘들다';
final _fri = DateTime(2026, 10, 2);

Future<String?> _tasks(String hint) async =>
    {'헬스': '헬스장 가기', '단어': '영어 단어 50개'}[hint];

Map<String, dynamic> _c(String name, Map<String, dynamic> args) => {
  'name': name,
  'arguments': args,
};

void main() {
  group('온라인 — 서버 diary 응답', () {
    test('제안서 예시: 지출·끝낸 할 일·일정·기분 네 건, 지출은 오늘·일정은 내일', () async {
      final plan = await analyzeDiary(
        _diary,
        online: true,
        now: _fri,
        matchTask: _tasks,
        serverParse: (_) async => {
          'success': true,
          'functions_called': [
            // 서버가 지출에 내일 날짜를 잘못 붙여도 조각에 날짜가 없으므로 지운다.
            _c('add_expense', {
              'amount': 4000,
              'merchant': '김밥',
              'date': '2026-10-03',
            }),
            _c('complete_task', {'task_hint': '헬스'}),
            _c('add_calendar', {
              'title': '회의 준비',
              'date': '2026-10-04',
              'time': '09:00',
            }),
            _c('record_mood', {'level': 2, 'note': '회의 준비가 힘들다'}),
          ],
        },
      );
      expect(plan.source, DiarySource.online);
      expect(plan.items.map((i) => '${i.kind.name} ${i.label}'), [
        'expense 4,000원 김밥',
        'task 헬스장 가기',
        'event 회의 준비',
        'mood 2',
      ]);
      expect((plan.calls[0]['arguments'] as Map).containsKey('date'), isFalse);
      final event = plan.calls[2]['arguments'] as Map;
      expect(event['date'], '2026-10-03', reason: "조각의 '내일'로 바로잡는다");
      expect(event['time'], '21:00');
      expect(event['ampm_inferred'], 1, reason: '9시는 오전·오후 모호 → 원탭 정정');
    });

    test('맞는 태스크가 없는 완료·0원·두 번째 기분은 버린다', () async {
      final plan = await planFromCalls(
        [
          _c('complete_task', {'task_hint': '산책'}),
          _c('add_expense', {'amount': 0}),
          _c('record_mood', {'level': 4}),
          _c('record_mood', {'level': 1}),
          _c('record_mood', {'level': 9}),
        ],
        source: DiarySource.online,
        matchTask: _tasks,
      );
      expect(plan.items.map((i) => '${i.kind.name} ${i.label}'), ['mood 4']);
      expect(plan.calls.length, 1);
    });

    test('지출 날짜는 상호가 문장에 그대로 있든 없든 같은 조각 규칙으로', () async {
      Object? dateOf(String text, Map<String, dynamic> expense) =>
          (harmonizeDiaryCalls(
                [_c('add_expense', expense)],
                text,
                now: _fri,
              ).single['arguments']
              as Map)['date'];
      const movie = '어제 영화 보고 팝콘 6천원 썼다';

      // 맞는 지난 날짜는 지키고 —
      expect(
        dateOf(movie, {'amount': 6000, 'merchant': '팝콘', 'date': '2026-10-01'}),
        '2026-10-01',
      );
      expect(
        dateOf(movie, {
          'amount': 6000,
          'merchant': 'CGV',
          'date': '2026-10-01',
        }),
        '2026-10-01',
      );
      // 틀린 미래 날짜는 오늘로.
      const lunch = '점심에 김밥 4천원, 내일 9시 회의 준비';
      expect(
        dateOf(lunch, {
          'amount': 4000,
          'merchant': '김밥천국',
          'date': '2026-10-03',
        }),
        isNull,
      );
      expect(
        dateOf(lunch, {'amount': 4000, 'merchant': '김밥', 'date': '2026-09-28'}),
        isNull,
        reason: '날짜 말이 없는 조각에 서버가 붙인 지난 날짜도 지운다',
      );
    });

    test('지난 일정은 버리고, 미래 일정을 일기의 \'어제\'로 옮기지 않는다', () async {
      final plan = await analyzeDiary(
        '어제 친구랑 영화 봤고, 팀장님이랑 얘기했다',
        online: true,
        now: _fri,
        matchTask: _tasks,
        serverParse: (_) async => {
          'success': true,
          'functions_called': [
            _c('add_calendar', {'title': '영화', 'date': '2026-10-01'}),
            _c('add_calendar', {'title': '발표 리허설', 'date': '2026-10-05'}),
          ],
        },
      );
      expect(plan.items.map((i) => '${i.kind.name} ${i.label}'), [
        'event 발표 리허설',
      ]);
      expect((plan.calls.single['arguments'] as Map)['date'], '2026-10-05');
    });

    test('서버에 닿지 못하면 기기 경로로', () async {
      final plan = await analyzeDiary(
        _diary,
        online: true,
        now: _fri,
        matchTask: _tasks,
        serverParse: (_) async => throw DioException(
          requestOptions: RequestOptions(path: '/parse'),
          type: DioExceptionType.connectionError,
        ),
      );
      expect(plan.source, DiarySource.offline);
      expect(plan.items, isNotEmpty);
    });

    test('한도 초과(402 게이트 거부)도 기기 경로로', () async {
      final plan = await analyzeDiary(
        _diary,
        online: true,
        now: _fri,
        matchTask: _tasks,
        serverParse: (_) async => throw DioException(
          requestOptions: RequestOptions(path: '/parse'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/parse'),
            statusCode: 402,
            data: {
              'detail': {
                'error_code': 'GATE_DENIED',
                'reason': 'limit_daily',
                'remaining': 0,
              },
            },
          ),
        ),
      );
      expect(plan.source, DiarySource.offline);
      expect(plan.items, isNotEmpty);
    });

    test('다른 서버 오류(401)는 기기 경로로 감추지 않는다', () async {
      await expectLater(
        analyzeDiary(
          _diary,
          online: true,
          now: _fri,
          matchTask: _tasks,
          serverParse: (_) async => throw DioException(
            requestOptions: RequestOptions(path: '/parse'),
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: RequestOptions(path: '/parse'),
              statusCode: 401,
            ),
          ),
        ),
        throwsA(isA<DioException>()),
      );
    });
  });

  group('기기 경로', () {
    test('제안서 예시를 규칙·사전만으로 네 건', () async {
      final plan = await analyzeDiary(
        _diary,
        online: false,
        matchTask: _tasks,
        serverParse: (_) async => fail('오프라인은 서버를 부르지 않는다'),
      );
      expect(plan.items.map((i) => '${i.kind.name} ${i.label}'), [
        'expense 4,000원 김밥',
        'task 헬스장 가기',
        'event 회의 준비',
        'mood 2',
      ]);
      expect(plan.items.last.detail, '내일 9시 회의 준비');
    });

    test('지난 일은 일정이 되지 않는다 — 어제 영화 보고 팝콘 6천원', () async {
      final plan = await analyzeDiary(
        '어제 영화 보고 팝콘 6천원 썼다',
        online: false,
        matchTask: _tasks,
        serverParse: (_) async => fail('오프라인은 서버를 부르지 않는다'),
        now: _fri,
      );
      expect(plan.items.map((i) => '${i.kind.name} ${i.label}'), [
        'expense 6,000원 문화',
      ]);
      expect(
        (plan.calls.single['arguments'] as Map)['date'],
        '2026-10-01',
        reason: "날짜 말이 없는 조각은 앞 조각의 '어제'를 따른다",
      );
    });

    test("오늘 이미 지난 시각도 일정이 아니다 — '어제 밤 1시'는 오늘 01:00", () async {
      final morning = DateTime(2026, 10, 2, 9);
      Future<List<String>> events(String text) async => [
        for (final c in await offlineDiaryCalls(text, now: morning))
          if (c['name'] == 'add_calendar')
            '${(c['arguments'] as Map)['date']} ${(c['arguments'] as Map)['time']}',
      ];
      expect(await events('어제 밤 1시 친구랑 통화'), isEmpty);
      expect(await events('오늘 저녁 7시 친구 약속'), ['2026-10-02 19:00']);
    });

    test('동사 없는 금액 — 사용처는 끝의 동사가 아니고, 분류를 채우고, 아낀 돈은 지출이 아니다', () async {
      Future<List<Map<String, dynamic>>> args(String text) async => [
        for (final c in await offlineDiaryCalls(text, now: _fri))
          if (c['name'] == 'add_expense')
            Map<String, dynamic>.from(c['arguments'] as Map),
      ];

      expect(await args('김밥 4천원 먹었다'), [
        {'amount': 4000, 'merchant': '김밥', 'category': '식비'},
      ]);
      expect(await args('커피 5천원 마셨다'), [
        {'amount': 5000, 'merchant': '커피', 'category': '카페'},
      ]);
      expect(await args('점심에 4천원'), [
        {'amount': 4000, 'category': '식비'},
      ], reason: '때 말은 사용처가 아니다');
      expect(await args('택시 안 타고 3천원 아꼈다'), isEmpty);
      expect(await args('커피값 5천원 절약했다'), isEmpty);
    });

    test('지출 날짜는 조각마다 — 앞 조각의 미래 날짜는 오늘로, 지난 날짜는 그대로', () async {
      Future<Object?> dateOf(String text) async => [
        for (final c in await offlineDiaryCalls(text, now: _fri))
          if (c['name'] == 'add_expense') (c['arguments'] as Map)['date'],
      ].single;

      expect(await dateOf('어제 친구 만나고 치킨 2만원'), '2026-10-01');
      expect(await dateOf('내일 9시 회의 있고 점심에 김밥 4천원'), isNull);
      expect(await dateOf('점심에 김밥 4천원'), isNull);
    });

    test('moodFromText — 센 표현부터, 이유 조각', () {
      expect(moodFromText('오늘 발표 최악이었다')?.level, 1);
      expect(moodFromText('시험 끝나서 너무 좋다')?.level, 5);
      expect(moodFromText('야근해서 피곤하다')?.level, 2);
      expect(moodFromText('보고서 끝내서 뿌듯했다')?.level, 4);
      expect(moodFromText('그냥 그런 하루')?.level, 3);
      expect(moodFromText('점심에 김밥 4천원'), isNull);
      expect(moodFromText('보고서 끝내서 뿌듯했다')?.note, '보고서 끝내서');
    });

    test('completedActivity — 끝낸 활동 명사', () {
      expect(completedActivity('저녁엔 헬스 다녀왔고'), '헬스');
      expect(completedActivity('영어 단어 외웠다'), '단어');
      expect(completedActivity('드디어 보고서 끝냈다'), '보고서');
      expect(completedActivity('내일 9시 회의'), isNull);
    });

    test('부정한 완료는 끝낸 일이 아니다 — 단서 \'안\'으로 엉뚱한 할 일을 고르지 않는다', () async {
      expect(completedActivity('운동 안 했다'), isNull);
      expect(completedActivity('운동 못 했다'), isNull);
      expect(completedActivity('헬스 못 다녀왔다'), isNull);
      expect(completedActivity('보고서 끝내지 못했다'), isNull);
      expect(completedActivity('공부 별로 안 했다'), isNull);
      final hints = <String>[];
      final plan = await analyzeDiary(
        '오늘 운동 안 했다',
        online: false,
        now: _fri,
        // 어떤 단서든 맞는 할 일이 있다고 답한다 — 단서가 나가면 바로 보인다.
        matchTask: (hint) async {
          hints.add(hint);
          return '안경 맞추기';
        },
        serverParse: (_) async => fail('오프라인은 서버를 부르지 않는다'),
      );
      expect(plan.items, isEmpty);
      expect(hints, isEmpty);
    });

    test('부정한 기분은 뒤집는다 — 행복하지 않았다·안 좋았다는 낮음', () {
      expect(moodFromText('행복하지 않았다')?.level, 2);
      expect(moodFromText('오늘 기분 안 좋았다')?.level, 2);
      expect(moodFromText('오늘 기분이 안좋았다')?.level, 2);
      expect(moodFromText('좋지 않은 하루였다')?.level, 2);
      expect(moodFromText('별로 좋지 않았다')?.level, 2);
      expect(moodFromText('너무 좋지는 않았다')?.level, 2);
      expect(moodFromText('최고는 아니었다')?.level, 2);
      expect(moodFromText('하나도 안 피곤했다')?.level, 3);
      expect(moodFromText('피곤했지만 못 쉬었다')?.level, 2, reason: "'~지만'은 부정이 아니다");
      expect(moodFromText('행복했다')?.level, 5, reason: '부정 없는 기분은 그대로');
      expect(moodFromText('보고서 끝내서 뿌듯했다')?.level, 4);
    });

    test('기분 표현만 떼고 같은 조각의 끝낸 일·지출은 남긴다', () async {
      Future<List<String>> items(String text) async => [
        for (final i in (await analyzeDiary(
          text,
          online: false,
          now: _fri,
          matchTask: _tasks,
          serverParse: (_) async => fail('오프라인은 서버를 부르지 않는다'),
        )).items)
          '${i.kind.name} ${i.label}',
      ];

      expect(await items('피곤했지만 헬스 다녀왔다'), ['task 헬스장 가기', 'mood 2']);
      expect(await items('행복하게 영어 단어 외웠다'), ['task 영어 단어 50개', 'mood 5']);
      expect(await items('너무 좋은 날 커피 5천원'), ['expense 5,000원 커피', 'mood 5']);
      expect(await items('오늘 기분 안 좋았다'), [
        'mood 2',
      ], reason: "남은 '오늘 기분 안'이 오늘 일정이 되지 않는다");
    });
  });
}

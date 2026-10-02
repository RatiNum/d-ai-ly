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
        'expense 6,000원',
      ]);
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
  });
}

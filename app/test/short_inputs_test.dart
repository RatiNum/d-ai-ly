// 짧게 친 입력이 끝까지 저장되는가 — 온라인(가짜 서버)·오프라인(실제 규칙 파서) 모두.
//
// 사용자가 문장 전체를 치지 않아도 되게: '커피 4500', '점심 9000원', '택시 15000',
// '헬스 완료', '내일 3시 회의', '토 7시 영화'. 제출 흐름(InputSubmissionController)을
// 그대로 지나 디스패처가 받을 호출을 본다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/input/data/input_submission_controller.dart';
import 'package:daily_app/features/input/data/short_forms.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ApiService {
  _Api(this.reply);

  final List<Map<String, dynamic>> Function(String text) reply;
  final texts = <String>[];

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    texts.add(text);
    return {
      'success': true,
      'message': '처리했어요.',
      'functions_called': reply(text),
    };
  }
}

class _Link extends ConnectivityService {
  _Link(this.connected);
  final bool connected;

  @override
  Future<bool> isConnected() async => connected;
}

class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _Log extends InteractionRepository {
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;
}

/// 오늘 이후 가장 가까운 토요일(오늘이 토요일이면 오늘).
String _nextSaturday() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return ymd(
    today.add(Duration(days: (DateTime.saturday - today.weekday) % 7)),
  );
}

String _tomorrow() {
  final now = DateTime.now();
  return ymd(DateTime(now.year, now.month, now.day + 1));
}

void main() {
  Future<(SubmitOutcome, List<Map<String, dynamic>>)> submit(
    String text, {
    _Api? api,
    Set<String> openTasks = const {},
  }) async {
    final applied = <Map<String, dynamic>>[];
    final outcome =
        await InputSubmissionController(
          api: api ?? _Api((_) => const []),
          connectivity: _Link(api != null),
          onDevice: _NoModel(),
          ruleBased: const RuleBasedOfflineLlm(),
          interactions: _Log(),
          openTaskExists: (hint) async =>
              openTasks.any((t) => t.contains(hint)),
        ).submit(
          text: text,
          contextTab: 'home',
          draftEnabled: false,
          apply: (calls) async => applied.addAll(calls),
          onInputConsumed: () {},
        );
    return (outcome, applied);
  }

  Map<String, dynamic> args(List<Map<String, dynamic>> calls) =>
      Map<String, dynamic>.from(calls.single['arguments'] as Map);

  group('오프라인 — 실제 규칙 파서', () {
    test('금액만 붙인 지출 메모', () async {
      for (final (text, amount, item, category) in [
        ('커피 4500', 4500, '커피', '카페'),
        ('점심 9000원', 9000, '점심', '식비'),
        ('택시 15000', 15000, '택시', '교통'),
      ]) {
        final (outcome, calls) = await submit(text);
        expect(outcome.kind, SubmitKind.offlineDone, reason: text);
        expect(calls.single['name'], 'add_expense', reason: text);
        expect(args(calls)['amount'], amount, reason: text);
        expect(args(calls)['merchant'], item, reason: text);
        expect(args(calls)['category'], category, reason: text);
        expect(args(calls)['date'], isNull, reason: '$text — 오늘');
      }
    });

    test('내일 3시 회의', () async {
      final (_, calls) = await submit('내일 3시 회의');
      expect(calls.single['name'], 'add_calendar');
      expect(args(calls), {
        'title': '회의',
        'date': _tomorrow(),
        'time': '15:00',
      });
    });

    test('토 7시 영화 — 한 글자 요일도 요일이다', () async {
      final (_, calls) = await submit('토 7시 영화');
      expect(calls.single['name'], 'add_calendar');
      expect(args(calls), {
        'title': '영화',
        'date': _nextSaturday(),
        'time': '19:00',
      });
    });

    test('헬스 완료 — 그 이름의 열린 할 일이 있으면 완료한다', () async {
      final (outcome, calls) = await submit('헬스 완료', openTasks: {'헬스 30분'});
      expect(outcome.kind, SubmitKind.offlineDone);
      expect(calls.single, {
        'name': 'complete_task',
        'arguments': {'task_hint': '헬스'},
      });
    });

    test('헬스 완료 — 열린 할 일이 없으면 아무것도 하지 않고 입력을 남긴다', () async {
      final (outcome, calls) = await submit('헬스 완료');
      expect(outcome.kind, SubmitKind.offlineUnavailable);
      expect(calls, isEmpty);
    });
  });

  group('온라인 — 서버 응답에 앱 규칙이 덧입혀진다', () {
    test('토 7시 영화 — 서버는 편 문장을 받고, 날짜는 앱이 계산한다', () async {
      final api = _Api(
        (_) => [
          {
            'name': 'add_calendar',
            // 모델이 날짜를 빠뜨려도 앱 규칙이 토요일로 채운다.
            'arguments': {'title': '영화', 'time': '19:00'},
          },
        ],
      );
      final (outcome, calls) = await submit('토 7시 영화', api: api);
      expect(outcome.kind, SubmitKind.backendDone);
      expect(api.texts, ['토요일 7시 영화']);
      expect(args(calls)['date'], _nextSaturday());
      expect(args(calls)['time'], '19:00');
    });

    test('짧은 지출·완료·일정이 서버 호출 그대로 반영된다', () async {
      final replies = <String, Map<String, dynamic>>{
        '커피 4500': {
          'name': 'add_expense',
          'arguments': {'amount': 4500, 'merchant': '커피', 'category': '카페'},
        },
        '헬스 완료': {
          'name': 'complete_task',
          'arguments': {'task_hint': '헬스'},
        },
        '내일 3시 회의': {
          'name': 'add_calendar',
          'arguments': {'title': '회의', 'date': '2020-01-01', 'time': '15:00'},
        },
      };
      for (final MapEntry(key: text, value: call) in replies.entries) {
        final (_, calls) = await submit(text, api: _Api((_) => [call]));
        expect(calls.single['name'], call['name'], reason: text);
      }
      final (_, event) = await submit(
        '내일 3시 회의',
        api: _Api((_) => [replies['내일 3시 회의']!]),
      );
      expect(args(event)['date'], _tomorrow(), reason: '날짜 말은 앱이 계산한다');
    });
  });

  group('짧은 꼴 펴기', () {
    test('문장 앞 한 글자 요일 + 시각만 요일로 편다', () {
      expect(expandWeekdayShorthand('토 7시 영화'), '토요일 7시 영화');
      expect(expandWeekdayShorthand('금 저녁 7시 약속'), '금요일 저녁 7시 약속');
      expect(expandWeekdayShorthand('다음 주 수 열 시 회의'), '다음 주 수요일 열 시 회의');
      expect(expandWeekdayShorthand('토요일 7시 영화'), '토요일 7시 영화');
      expect(expandWeekdayShorthand('일 3개 끝내기'), '일 3개 끝내기');
      expect(expandWeekdayShorthand('월 2시간 운동'), '월 2시간 운동');
      expect(expandWeekdayShorthand('커피 4500'), '커피 4500');
    });

    test('끝낸 일의 이름만 할 일 힌트다', () {
      expect(completionHintOf('헬스 완료'), '헬스');
      expect(completionHintOf('영어 단어 다 했어'), '영어 단어');
      expect(completionHintOf('오늘 헬스 했어!'), '헬스');
      expect(completionHintOf('보고서 끝냈어요'), '보고서');
      expect(completionHintOf('방금 끝냈어'), isNull);
      expect(completionHintOf('그거 완료'), isNull);
      expect(completionHintOf('커피 4500 결제 완료'), isNull);
      expect(completionHintOf('내일 회의 준비 완료'), isNull);
      expect(completionHintOf('헬스'), isNull);
    });
  });
}

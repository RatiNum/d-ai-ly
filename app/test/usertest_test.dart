// 웹 사용자 테스트 — 과제 판정, 진행 단계, 보내는 기록, 이어 하기, SUS 점수.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/features/usability/data/usability_probe.dart';
import 'package:daily_app/features/usertest/data/usertest_plan.dart';
import 'package:daily_app/features/usertest/data/usertest_survey.dart';
import 'package:daily_app/features/usertest/data/usertest_uploader.dart';
import 'package:daily_app/features/usertest/usertest_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 보낸 묶음을 적고 200 으로 답한다. [fail] 이면 연결 오류를 낸다.
class _Server implements HttpClientAdapter {
  final batches = <Map<String, Object?>>[];
  bool fail = false;

  List<Map<String, Object?>> get events => [
    for (final b in batches)
      for (final e in b['events'] as List) (e as Map).cast<String, Object?>(),
  ];

  List<Map<String, Object?>> ofType(String type) =>
      events.where((e) => e['type'] == type).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (fail) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    final data = options.data is String
        ? jsonDecode(options.data as String)
        : options.data;
    batches.add((data as Map).cast<String, Object?>());
    return ResponseBody.fromString(
      '{"ok":true}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// 메모리 속 앱 상태.
class _World implements UtWorld {
  final calendar = <Map<String, Object?>>[];
  final expenses = <Map<String, Object?>>[];
  final alarmList = <SavedAlarm>[];
  final goals = <DateTime>[];

  @override
  Future<List<Map<String, Object?>>> calendarOn(String date) async =>
      calendar.where((r) => r['date'] == date).toList();

  @override
  Future<List<Map<String, Object?>>> expensesOn(String date) async =>
      expenses.where((r) => r['date'] == date).toList();

  @override
  Future<double> expenseSum(String fromDate, String toDate) async {
    var s = 0.0;
    for (final r in expenses) {
      final d = r['date'] as String;
      if (d.compareTo(fromDate) >= 0 && d.compareTo(toDate) <= 0) {
        s += (r['amount'] as num).toDouble();
      }
    }
    return s;
  }

  @override
  Future<List<SavedAlarm>> alarms() async => alarmList;

  @override
  Future<int> goalsCreatedSince(DateTime at) async =>
      goals.where((g) => !g.isBefore(at)).length;

  @override
  Future<void> addCalendar({
    required String title,
    required String date,
    required String time,
  }) async => calendar.add({'title': title, 'date': date, 'time': time});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 2026-11-24(화) 10:00 — 다음 주 목요일은 12-03.
  final now = DateTime(2026, 11, 24, 10);

  late _Server server;
  late _World world;
  late StreamController<UsabilitySignal> usability;
  late StreamController<Map<String, Object?>> exhibit;

  UtController make() {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = server;
    return UtController(
      world: world,
      uploader: (s) => UtUploader(session: s, dio: dio, clock: () => now),
      clock: () => now,
      usability: usability.stream,
      exhibit: exhibit.stream,
      settle: Duration.zero,
      pollEvery: Duration.zero,
    );
  }

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    world = _World();
    usability = StreamController.broadcast(sync: true);
    exhibit = StreamController.broadcast(sync: true);
  });

  tearDown(() async {
    await usability.close();
    await exhibit.close();
  });

  Future<UtController> toFirstTask() async {
    final c = make();
    await c.ready;
    await c.acceptConsent({'w': 390});
    await c.submitProfile(age: '20대', tools: ['memo'], frequency: '가끔');
    await settle();
    return c;
  }

  group('과제 날짜', () {
    test('다음 주 목요일은 한국식 주(월요일 시작)로 센다', () {
      expect(ymdOf(UtDates(DateTime(2026, 11, 24)).nextThursday), '2026-12-03');
      // 일요일은 아직 이번 주 — 다음 주 목요일은 나흘 뒤.
      expect(ymdOf(UtDates(DateTime(2026, 11, 22)).nextThursday), '2026-11-26');
      expect(utDayLabel(DateTime(2026, 12, 3)), '12월 3일 목요일');
    });
  });

  group('SUS 점수', () {
    test('모두 보통이면 50, 가장 좋은 답이면 100, 하나라도 비면 계산하지 않는다', () {
      expect(susScore(List.filled(10, 3)), 50);
      expect(susScore([for (var i = 0; i < 10; i++) i.isEven ? 5 : 1]), 100);
      expect(susScore([for (var i = 0; i < 10; i++) i.isEven ? 1 : 5]), 0);
      expect(susScore([...List.filled(9, 3), null]), isNull);
    });
  });

  group('진행', () {
    test('저장 신호가 오면 실제 기록으로 판정해 끝내고 쉬움 정도를 묻는다', () async {
      final c = await toFirstTask();
      expect(c.state.stage, UtStage.task);
      expect(c.state.task.id, 'U1');
      c.startTask();
      c.noteTap();
      c.noteTap();
      // 다른 금액이 저장되면 아직 끝나지 않는다.
      world.expenses.add({'amount': 3000, 'date': '2026-11-24'});
      usability.add(const SavedSignal(UsabilityMethod.quick, ['expense']));
      await settle();
      expect(c.state.stage, UtStage.task);
      world.expenses.add({'amount': 3800, 'date': '2026-11-24'});
      usability.add(const SavedSignal(UsabilityMethod.sentence, ['expense']));
      await settle();
      expect(c.state.stage, UtStage.rating);
      expect(c.state.lastSuccess, isTrue);

      await c.submitEase(6, '쉬웠어요 010-1234-5678');
      await settle();
      expect(c.state.stage, UtStage.task);
      expect(c.state.task.id, 'U2');

      final task = server.ofType('task').single['data'] as Map;
      expect(task['id'], 'U1');
      expect(task['success'], isTrue);
      expect(task['end'], 'auto');
      expect(task['taps'], 2);
      expect(task['methods'], ['quick', 'sentence']);
      final ease = server.ofType('ease').single['data'] as Map;
      expect(ease['score'], 6);
      expect(ease['comment'], isNot(contains('010-1234-5678')));
      // 순번은 이어진다(서버가 중복을 거른다).
      final seqs = server.events.map((e) => e['seq']).toList();
      expect(seqs, [for (var i = 0; i < seqs.length; i++) i]);
    });

    test('다 했어요를 눌렀는데 기록이 없으면 알려 주고, 넘어가면 확인 안 됨으로 남긴다', () async {
      final c = await toFirstTask();
      c.startTask();
      await c.claimDone();
      expect(c.state.notFound, isTrue);
      expect(c.state.stage, UtStage.task);
      await c.giveUp();
      await settle();
      final task = server.ofType('task').single['data'] as Map;
      expect(task['end'], 'unverified');
      expect(task['success'], isFalse);
    });

    test('고치기 과제는 고칠 일정이 없으면 넣어 두고, 옮겨지면 성공이다', () async {
      final c = await toFirstTask();
      // U1~U3 은 건너뛴다.
      for (var i = 0; i < 3; i++) {
        await c.giveUp();
        await c.submitEase(4, '');
        await settle();
      }
      expect(c.state.task.id, 'U4');
      expect(world.calendar.single['title'], '치과 예약');
      expect(world.calendar.single['date'], '2026-12-03');
      c.startTask();
      world.calendar.single['time'] = '16:00';
      exhibit.add({'type': 'input', 'id': 'x1', 'typed': '치과 4시로 옮겨줘'});
      await settle();
      expect(c.state.stage, UtStage.rating);
      final u4 = server.ofType('task').last['data'] as Map;
      expect(u4['id'], 'U4');
      expect(u4['success'], isTrue);
      expect(u4['sentences'], 1);
      expect((u4['prepare'] as Map)['seeded'], isTrue);
      final input = server.ofType('input').single['data'] as Map;
      expect(input['where'], 'U4');
    });

    test('찾아보기 과제는 적은 답을 이번 달 지출 합계와 맞춘다', () async {
      final c = await toFirstTask();
      for (var i = 0; i < 6; i++) {
        await c.giveUp();
        await c.submitEase(4, '');
        await settle();
      }
      expect(c.state.task.id, 'U7');
      world.expenses
        ..add({'amount': 3800, 'date': '2026-11-24'})
        ..add({'amount': 12000, 'date': '2026-11-02'})
        ..add({'amount': 9999, 'date': '2026-10-31'});
      c.startTask();
      await c.submitAnswer('15,800원');
      await settle();
      final u7 = server.ofType('task').last['data'] as Map;
      expect(u7['success'], isTrue);
      expect(u7['end'], 'answered');
      await c.submitEase(5, '');
      expect(c.state.task.id, 'U8');
    });

    test('사진 과제는 포스터의 일정이 하나라도 저장되면 성공이다', () async {
      final c = await toFirstTask();
      for (var i = 0; i < 7; i++) {
        await c.giveUp();
        await c.submitEase(4, '');
        await settle();
      }
      expect(c.state.task.id, 'U8');
      expect(c.state.task.sampleImage, 'usertest/poster.png');
      c.startTask();
      await c.claimDone();
      expect(c.state.notFound, isTrue);
      world.calendar
        ..add({'title': '캡스톤 작품 전시', 'date': '2026-12-03', 'time': '10:00'})
        ..add({'title': '해커톤 결선 발표', 'date': '2026-12-05', 'time': '13:30'});
      await c.claimDone();
      await settle();
      final u8 = server.ofType('task').last['data'] as Map;
      expect(u8['id'], 'U8');
      expect(u8['success'], isTrue);
      expect((u8['detail'] as Map)['poster_events'], 2);
      await c.submitEase(5, '');
      expect(c.state.stage, UtStage.free);
    });

    test('자유 입력은 원하는 대로 저장됐는지 묻고, 설문을 내면 끝난다', () async {
      final c = await toFirstTask();
      for (var i = 0; i < utTasks.length; i++) {
        await c.giveUp();
        await c.submitEase(4, '');
        await settle();
      }
      expect(c.state.stage, UtStage.free);
      exhibit.add({'type': 'input', 'id': 'f1', 'typed': '낼 3시 치과'});
      expect(c.state.unrated?.id, 'f1');
      await c.rateFree('f1', false, comment: '오후 3시로 넣고 싶었어요');
      expect(c.state.unrated, isNull);
      await c.finishFree();
      expect(c.state.stage, UtStage.survey);
      await c.submitSurvey(
        sus: List.filled(10, 4),
        custom: {'accurate': 5, 'evidence': notUsed},
        bestMethod: 'sentence',
        nps: 8,
        good: '빠르다',
        bad: '',
        wish: '',
      );
      expect(c.state.stage, UtStage.done);
      await settle();
      final survey = server.ofType('survey').single['data'] as Map;
      expect(survey['sus_score'], 50);
      expect(server.ofType('done'), hasLength(1));
      expect(server.ofType('free_rating').single['data'], containsPair('ok', false));
    });

    test('창을 새로 고치면 같은 참가로 이어 하고, 못 보낸 기록도 이어서 보낸다', () async {
      server.fail = true;
      final c = await toFirstTask();
      final session = c.state.session;
      c.dispose();
      expect(server.batches, isEmpty);

      server.fail = false;
      final again = make();
      await again.ready;
      await settle();
      await settle();
      // 보낸 뒤에는 이 브라우저에 쌓인 것이 없다.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('usertest_outbox'), '[]');
      expect(again.state.session, session);
      expect(again.state.stage, UtStage.task);
      expect(again.state.task.id, 'U1');
      // 실패했던 동의·기본 정보가 이어서 나간다.
      expect(server.ofType('consent'), hasLength(1));
      expect(server.ofType('profile'), hasLength(1));
      expect(server.batches.first['session'], session);
    });
  });

  test('입력 기록의 전화번호·이메일은 어디에 있든 가린다', () {
    final masked = maskEvent({
      'typed': '김밥 010-1234-5678',
      'calls': [
        {
          'name': 'add_calendar',
          'arguments': {'title': 'a@b.com 미팅'},
        },
      ],
      'ms': 120,
    });
    expect(jsonEncode(masked), isNot(contains('010-1234-5678')));
    expect(jsonEncode(masked), isNot(contains('a@b.com')));
    expect(masked['ms'], 120);
  });
}

String ymdOf(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

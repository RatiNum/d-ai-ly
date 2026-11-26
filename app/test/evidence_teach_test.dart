// 근거 보기의 '다르게 이해했다면 알려 주세요'(11-26) — 사용자가 자기 습관이나 맞는 해석을
// 말로 알려 주면 기억해 두고(다음 입력부터 서버에 함께 보낸다) 방금 기록도 바로잡는다.
// 시트에는 언어 모델·앱 검증 같은 안쪽 구조 설명을 두지 않는다.
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/data/input_evidence.dart';
import 'package:daily_app/features/input/data/input_submission_controller.dart';
import 'package:daily_app/core/services/verification_note.dart';
import 'package:daily_app/features/input/data/user_note_rules.dart';
import 'package:daily_app/features/input/data/user_notes.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/input/widgets/evidence_sheet.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  _Api({this.response = const {}, this.correction = const {}});

  final Map<String, dynamic> response;
  final Map<String, dynamic> correction;
  final corrections = <(String, String)>[];
  final parsed = <String>[];

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    parsed.add(text);
    return response;
  }

  @override
  Future<Map<String, dynamic>> parseCorrection({
    required String note,
    required String original,
    String contextTab = 'home',
  }) async {
    corrections.add((note, original));
    return correction;
  }
}

class _Link extends ConnectivityService {
  _Link([this.on = true]);
  final bool on;
  @override
  Future<bool> isConnected() async => on;
}

class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _Log extends InteractionRepository {
  final logged = <String>[];
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    logged.add(inputText);
    return 1;
  }

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      const [];
}

class _FakeCalendar extends CalendarRepository {
  final events = <int, Map<String, Object?>>{};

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
    final id = events.length + 1;
    events[id] = {'title': title, 'date': date, 'time': time};
    return id;
  }
}

Map<String, dynamic> _done(List<Map<String, dynamic>> calls) => {
  'success': true,
  'message': '처리했어요.',
  'functions_called': calls,
};

Widget _sheetApp(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('ko'),
  home: home,
);

final _evidence = buildInputEvidence(
  text: '내일 3시 치과',
  origin: EvidenceOrigin.server,
  calls: const [
    {
      'name': 'add_calendar',
      'arguments': {'title': '치과', 'date': '2026-11-27', 'time': '15:00'},
    },
  ],
  applied: const [],
  appliedFrom: const [],
  now: DateTime(2026, 11, 26, 13),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserNotes.debugReset();
  });

  testWidgets('시트에 안쪽 구조 설명이 없고, 맨 아래에 알려 주기 칸이 있다', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _sheetApp(Scaffold(body: EvidenceSheet(evidence: _evidence))),
    );
    await tester.pumpAndSettle();
    for (final internal in ['언어 모델', '서버의', '앱이 하나하나', '앱이 계산', '기기 안의']) {
      expect(find.textContaining(internal), findsNothing, reason: internal);
    }
    expect(find.text('다르게 이해했다면 알려 주세요'), findsOneWidget);
    expect(find.byKey(const Key('evidence-teach')), findsOneWidget);
    // 비어 있으면 보낼 수 없다.
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, '알려 주기')),
      isA<FilledButton>().having((b) => b.onPressed, 'onPressed', isNull),
    );
  });

  testWidgets('입력바 밖에서 연 시트는 기억만 하고, 기억한 것을 보고 잊게 할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _sheetApp(Scaffold(body: EvidenceSheet(evidence: _evidence))),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('evidence-teach')),
      '나는 평일 저녁 7시에 운동해',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '알려 주기'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('기억했어요. 다음 입력부터 이렇게 이해할게요.')), findsOneWidget);
    expect(await UserNotes.texts(), ['나는 평일 저녁 7시에 운동해']);
    expect(UserNotes.notes.value.single.sentence, '내일 3시 치과');

    await tester.tap(find.text('기억하고 있는 것 1개'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('나는 평일 저녁 7시에 운동해')), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '잊기'));
    await tester.pumpAndSettle();
    expect(await UserNotes.texts(), isEmpty);
    expect(find.textContaining('기억하고 있는 것'), findsNothing);
  });

  testWidgets('입력바에서 연 시트는 닫고 그 말을 넘긴다', (tester) async {
    final taught = <String>[];
    await tester.pumpWidget(
      _sheetApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showEvidenceSheet(
                context,
                _evidence,
                onTeach: (note) async => taught.add(note),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('evidence-teach')));
    await tester.enterText(
      find.byKey(const Key('evidence-teach')),
      '치과는 오전 10시였어',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '알려 주기'));
    await tester.pumpAndSettle();
    expect(taught, ['치과는 오전 10시였어']);
    expect(find.byType(EvidenceSheet), findsNothing);
  });

  testWidgets('입력바 끝까지: 근거 보기 → 습관을 알려 주면 기억했다고 알리고, 고치기로 서버에 묻는다', (
    tester,
  ) async {
    NotificationService.debugReset();
    addTearDown(NotificationService.debugReset);
    final api = _Api(
      response: _done([
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과', 'date': '2026-11-27', 'time': '15:00'},
        },
      ]),
      correction: _done(const []),
    );
    final log = _Log();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Link()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          calendarRepositoryProvider.overrideWithValue(_FakeCalendar()),
          interactionRepositoryProvider.overrideWithValue(log),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('ko'),
          home: Scaffold(bottomNavigationBar: BottomInputBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '내일 3시 치과');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('근거 보기'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('evidence-teach')));
    await tester.enterText(
      find.byKey(const Key('evidence-teach')),
      '나는 치과를 늘 오전에 가',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '알려 주기'));
    await tester.pumpAndSettle();

    expect(api.corrections, [('나는 치과를 늘 오전에 가', '내일 3시 치과')]);
    expect(api.parsed, ['내일 3시 치과'], reason: '알려 준 말은 새 입력으로 보내지 않는다');
    expect(find.text(keepAll('기억했어요. 다음 입력부터 이렇게 이해할게요.')), findsOneWidget);
    expect(await UserNotes.texts(), ['나는 치과를 늘 오전에 가']);
    expect(log.logged, ['내일 3시 치과'], reason: '최근 입력에 남기지 않는다');
  });

  group('고치기 제출', () {
    InputSubmissionController make(_Api api, {bool online = true}) =>
        InputSubmissionController(
          api: api,
          connectivity: _Link(online),
          onDevice: _NoModel(),
          ruleBased: const RuleBasedOfflineLlm(),
          interactions: _Log(),
        );

    test('고칠 원문이 있으면 parseCorrection 으로 묻고 돌려받은 고치기를 반영한다', () async {
      final api = _Api(
        correction: _done([
          {
            'name': 'edit_record',
            'arguments': {'target_hint': '치과', 'time': '10:00'},
          },
        ]),
      );
      final applied = <List<Map<String, dynamic>>>[];
      final out = await make(api).submit(
        text: '치과는 오전 10시였어',
        contextTab: 'home',
        draftEnabled: true,
        correcting: '내일 3시 치과',
        apply: (calls) async => applied.add(calls),
        onInputConsumed: () {},
      );
      expect(out.kind, SubmitKind.backendDone);
      // 문장은 입력과 같은 정규화를 지난다('10시였어' → '10시 였어').
      expect(api.corrections.single.$1, contains('오전 10시'));
      expect(api.corrections.single.$2, '내일 3시 치과');
      expect(api.parsed, isEmpty);
      expect(applied.single.single['name'], 'edit_record');
    });

    test('오프라인이면 기기 경로로 새 기록을 만들지 않는다', () async {
      final api = _Api();
      final applied = <List<Map<String, dynamic>>>[];
      final out = await make(api, online: false).submit(
        text: '치과는 오전 10시였어',
        contextTab: 'home',
        draftEnabled: false,
        correcting: '내일 3시 치과',
        apply: (calls) async => applied.add(calls),
        onInputConsumed: () {},
      );
      expect(out.kind, SubmitKind.offlineUnavailable);
      expect(applied, isEmpty);
      expect(api.corrections, isEmpty);
    });
  });

  group('서버로 보내는 본문', () {
    late List<Object?> sent;
    ApiService api() {
      sent = [];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              sent.add(o.data);
              h.resolve(Response(requestOptions: o, data: _done(const [])));
            },
          ),
        );
      return ApiService(dio);
    }

    test('알려 준 것이 있으면 입력마다 user_notes 로 함께 보낸다', () async {
      final a = api();
      await a.parse(text: '점심 9000원');
      expect((sent.single as Map).containsKey('user_notes'), isFalse);
      await UserNotes.add('점심은 보통 회사 근처에서 먹어');
      await a.parse(text: '점심 9000원');
      expect((sent.last as Map)['user_notes'], ['점심은 보통 회사 근처에서 먹어']);
    });

    test('고치기는 correcting 에 원문을 싣는다', () async {
      final a = api();
      await a.parseCorrection(note: '오전 10시였어', original: '내일 3시 치과');
      final body = sent.single as Map;
      expect(body['text'], '오전 10시였어');
      expect(body['correcting'], '내일 3시 치과');
    });
  });

  group('알려 준 습관의 시각', () {
    Map<String, dynamic> cal(String title, {String? time}) => {
      'name': 'add_calendar',
      'arguments': {'title': title, 'date': '2026-11-28', 'time': ?time},
    };

    test('문장에 시각이 없고, 제목 낱말과 시각을 담은 말이 있으면 그 시각으로', () {
      final r = applyNoteTimes(
        [cal('치과')],
        '모레 치과',
        ['점심은 회사 근처', '나는 치과를 늘 오전 10시에 가'],
      );
      expect(r.calls.single['arguments']['time'], '10:00');
      expect(r.notes.single.kind, NoteKind.timeFromNote);
      expect(r.notes.single.before, '나는 치과를 늘 오전 10시에 가');
    });

    test('문장에 시각이 있거나, 제목이 다르거나, 말에 시각이 없으면 그대로', () {
      const notes = ['나는 치과를 늘 오전 10시에 가', '헬스는 저녁에 가'];
      expect(
        applyNoteTimes(
          [cal('치과', time: '15:00')],
          '모레 3시 치과',
          notes,
        ).calls.single['arguments']['time'],
        '15:00',
      );
      expect(applyNoteTimes([cal('미용실')], '모레 미용실', notes).notes, isEmpty);
      expect(
        applyNoteTimes([cal('헬스')], '내일 헬스', notes).notes,
        isEmpty,
        reason: '저녁은 시 표현이 아니다',
      );
    });

    test('서버 경로에서 알려 준 시각이 채워지고 근거에 남는다', () async {
      await UserNotes.add('나는 치과를 늘 오전 10시에 가');
      final api = _Api(response: _done([cal('치과')]));
      final applied = <List<Map<String, dynamic>>>[];
      final logic = InputSubmissionController(
        api: api,
        connectivity: _Link(),
        onDevice: _NoModel(),
        ruleBased: const RuleBasedOfflineLlm(),
        interactions: _Log(),
      );
      await logic.submit(
        text: '모레 치과',
        contextTab: 'home',
        draftEnabled: false,
        apply: (calls) async => applied.add(calls),
        onInputConsumed: () {},
      );
      expect(applied.single.single['arguments']['time'], '10:00');
    });
  });
}

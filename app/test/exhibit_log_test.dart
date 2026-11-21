// 전시 기록 — 입력·정정 이벤트를 파일에 붙이고, 학습·평가 후보로 바꿔 내보낸다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/features/exhibit/data/exhibit_log_store.dart';
import 'package:daily_app/features/exhibit/data/exhibit_probe.dart';
import 'package:daily_app/features/exhibit/data/exhibit_training.dart';
import 'package:daily_app/features/exhibit/exhibit_controller.dart';
import 'package:daily_app/features/exhibit/widgets/exhibit_log_widgets.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _input(
  String id,
  String text,
  List<Map<String, dynamic>> calls, {
  String outcome = 'backendDone',
}) => {
  'type': 'input',
  'id': id,
  'today': '2026-11-26',
  'typed': text,
  'text': text,
  'path': 'server',
  'raw': calls,
  'calls': calls,
  'outcome': outcome,
};

Map<String, Object?> _fix(String ref, String kind, [Map<String, Object?>? d]) =>
    {'type': 'fix', 'ref': ref, 'kind': kind, ...?d};

void main() {
  group('학습·평가 후보', () {
    test('고치지 않은 입력은 그대로 정답 후보(confirmed), 내부 표시는 뺀다', () {
      final rows = exhibitTrainingRows([
        _input('a', '내일 3시 치과', [
          {
            'name': 'add_calendar',
            'arguments': {
              'title': '치과',
              'date': '2026-11-27',
              'time': '15:00',
              'ampm_inferred': true,
            },
          },
        ]),
      ]);
      expect(rows.single['status'], 'confirmed');
      final call = (rows.single['expected']! as List).single as Map;
      expect(call['arguments'], {
        'title': '치과',
        'date': '2026-11-27',
        'time': '15:00',
      });
    });

    test('오전/오후 정정은 시각과 끝 시각을 함께 뒤집어 반영한다(corrected)', () {
      final rows = exhibitTrainingRows([
        _input('a', '모레 9시 회의', [
          {
            'name': 'add_calendar',
            'arguments': {'title': '회의', 'time': '21:00', 'end_time': '22:00'},
          },
        ]),
        _fix('a', 'ampm', {
          'target': 'calendar',
          'from': '21:00',
          'to': '09:00',
        }),
      ]);
      expect(rows.single['status'], 'corrected');
      expect(rows.single['fixes'], ['ampm']);
      final a = ((rows.single['expected']! as List).single as Map)['arguments'];
      expect(a, {'title': '회의', 'time': '09:00', 'end_time': '10:00'});
    });

    test('날짜를 옮긴 지출(날짜 인자 없음 = 오늘)과 분류 변경을 반영한다', () {
      final rows = exhibitTrainingRows([
        _input('a', '점심 9천원', [
          {
            'name': 'add_expense',
            'arguments': {'amount': 9000, 'category': '쇼핑'},
          },
        ]),
        _fix('a', 'move', {
          'target': 'expense',
          'from': '2026-11-26',
          'to': '2026-11-25',
        }),
        _fix('a', 'category', {'from': '쇼핑', 'to': '식비'}),
      ]);
      final a = ((rows.single['expected']! as List).single as Map)['arguments'];
      expect(a, {'amount': 9000, 'category': '식비', 'date': '2026-11-25'});
    });

    test('시각 정하기 칩은 종일 일정에 그 시각을 넣어 반영한다', () {
      final rows = exhibitTrainingRows([
        _input('a', '금욜 저녁 회식', [
          {
            'name': 'add_calendar',
            'arguments': {'title': '회식', 'date': '2026-11-27'},
          },
        ]),
        _fix('a', 'set_time', {'target': 'calendar', 'to': '19:00'}),
      ]);
      final a = ((rows.single['expected']! as List).single as Map)['arguments'];
      expect(a, {'title': '회식', 'date': '2026-11-27', 'time': '19:00'});
    });

    test('되돌린 입력·실패한 입력은 정답을 비워 둔다', () {
      final rows = exhibitTrainingRows([
        _input('a', '커피 4500', [
          {
            'name': 'add_expense',
            'arguments': {'amount': 4500},
          },
        ]),
        _fix('a', 'undo', {
          'kinds': ['expense'],
        }),
        _input('b', '음', const [], outcome: 'offlineUnavailable'),
      ]);
      expect(rows.map((r) => r['status']), ['undone', 'failed']);
      expect(rows.every((r) => r['expected'] == null), isTrue);
    });

    test('전화번호·이메일은 가린다', () {
      expect(
        maskPersonal('민지 010-1234-5678 a.b@x.com 15000원 2026-11-26'),
        '민지 [전화번호] [이메일] 15000원 2026-11-26',
      );
      final rows = exhibitTrainingRows([
        _input('a', '01012345678로 연락', [
          {
            'name': 'add_calendar',
            'arguments': {'title': '01012345678 연락'},
          },
        ]),
      ]);
      expect(rows.single['input'], '[전화번호]로 연락');
      expect(jsonEncode(rows.single), isNot(contains('01012345678')));
    });
  });

  group('저장·내보내기', () {
    late Directory tmp;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tmp = await Directory.systemTemp.createTemp('exhibit');
      ExhibitProbe.resetForTest();
    });
    tearDown(() => tmp.delete(recursive: true));

    ProviderContainer make() {
      final c = ProviderContainer(
        overrides: [
          exhibitLogStoreProvider.overrideWithValue(
            ExhibitLogStore(directory: () async => tmp),
          ),
          exhibitClockProvider.overrideWithValue(
            () => DateTime(2026, 11, 26, 14, 5),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    test('꺼져 있으면 기록하지 않고, 켜면 입력과 정정을 파일에 붙인다', () async {
      final c = make();
      c.read(exhibitLogControllerProvider);
      await settle();
      ExhibitProbe.input(
        typed: 'x',
        text: 'x',
        tab: 'home',
        path: 'server',
        raw: const [],
        calls: const [],
        notes: const [],
        outcome: 'backendDone',
        ms: 1,
      );
      await settle();
      expect(c.read(exhibitLogControllerProvider).inputs, 0);

      await c.read(exhibitLogControllerProvider.notifier).setEnabled(true);
      ExhibitProbe.input(
        typed: '낼3시치과',
        text: '내일 3시 치과',
        tab: 'home',
        path: 'server',
        raw: const [],
        outcome: 'backendDone',
        ms: 800,
        notes: const [],
        calls: const [
          {
            'name': 'add_calendar',
            'arguments': {'title': '치과', 'time': '15:00'},
          },
        ],
      );
      ExhibitProbe.corrected('ampm', {
        'target': 'calendar',
        'from': '15:00',
        'to': '03:00',
      });
      await settle();
      final s = c.read(exhibitLogControllerProvider);
      expect((s.inputs, s.fixes), (1, 1));

      final events = await c.read(exhibitLogStoreProvider).readAll();
      expect(events.map((e) => e['type']), ['input', 'fix']);
      expect(events.last['ref'], events.first['id']);

      // 다시 켜도(앱 재시작) 건수를 파일에서 읽는다.
      final again = make();
      again.read(exhibitLogControllerProvider);
      await settle();
      expect(again.read(exhibitLogControllerProvider).enabled, isTrue);
      expect(again.read(exhibitLogControllerProvider).inputs, 1);
    });

    test('내보내기는 후보·원본 두 파일, 지우면 0건', () async {
      final c = make();
      await c.read(exhibitLogControllerProvider.notifier).setEnabled(true);
      ExhibitProbe.input(
        typed: '010-1111-2222 내일 3시',
        text: '010-1111-2222 내일 3시',
        tab: 'home',
        path: 'server',
        raw: const [],
        notes: const [],
        outcome: 'backendDone',
        ms: 1,
        calls: const [
          {
            'name': 'add_calendar',
            'arguments': {'title': '통화', 'time': '15:00'},
          },
        ],
      );
      await settle();
      final out = await Directory('${tmp.path}/out').create();
      final files = await c
          .read(exhibitLogControllerProvider.notifier)
          .writeExport(into: out);
      expect(files.map((f) => f.uri.pathSegments.last), [
        'exhibit_candidates_20261126_1405.jsonl',
        'exhibit_events_20261126_1405.jsonl',
      ]);
      for (final f in files) {
        final body = await f.readAsString();
        expect(body, isNot(contains('1111-2222')));
        expect(body.trim().split('\n'), hasLength(1));
      }
      final row = jsonDecode((await files.first.readAsString()).trim()) as Map;
      expect(row['status'], 'confirmed');

      await c.read(exhibitLogControllerProvider.notifier).clear();
      expect(c.read(exhibitLogControllerProvider).inputs, 0);
      expect(await c.read(exhibitLogStoreProvider).readAll(), isEmpty);
    });
  });

  testWidgets('설정에서 켜면 화면 위 표시가 뜨고, 입력이 들어오면 건수가 는다', (tester) async {
    ExhibitProbe.resetForTest();
    final store = _MemStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [exhibitLogStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => ExhibitLayer(child: child!),
          home: const Scaffold(body: ExhibitLogSettingsTile()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('입력한 문장을 개선용으로 기록하고 있어요'), findsNothing);
    expect(find.text('기록 내보내기'), findsNothing);

    await tester.tap(find.text('전시 기록'));
    await tester.pumpAndSettle();
    expect(store.on, isTrue);
    expect(find.text('입력한 문장을 개선용으로 기록하고 있어요'), findsOneWidget);
    expect(find.text('입력 0건 · 정정 0건'), findsOneWidget);

    ExhibitProbe.input(
      typed: '커피 4500',
      text: '커피 4500원',
      tab: 'home',
      path: 'server',
      raw: const [],
      notes: const [],
      outcome: 'backendDone',
      ms: 1,
      calls: const [
        {
          'name': 'add_expense',
          'arguments': {'amount': 4500},
        },
      ],
    );
    ExhibitProbe.corrected('undo', const {
      'kinds': ['expense'],
    });
    await tester.pumpAndSettle();
    expect(find.text('입력 1건 · 정정 1건'), findsOneWidget);
    expect(store.events.map((e) => e['type']), ['input', 'fix']);
  });
}

class _MemStore extends ExhibitLogStore {
  bool on = false;
  final events = <Map<String, Object?>>[];

  @override
  Future<bool> enabled() async => on;

  @override
  Future<void> setEnabled(bool value) async => on = value;

  @override
  Future<void> append(Map<String, Object?> event) async => events.add(event);

  @override
  Future<List<Map<String, Object?>>> readAll() async => List.of(events);

  @override
  Future<void> clear() async => events.clear();
}

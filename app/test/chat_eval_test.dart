// 대화 읽기 평가 — docs/experiments/chat/chat_cases.json 30건.
//
//  1. 앱의 대화 복원(붙여 넣은 대화 → 메시지)이 모든 사례를 읽는지, 서버로 보낼 요청에 이름이
//     없는지 확인하고, 그 요청을 chat_transcripts.json 으로 남긴다(온라인 측정 스크립트가 읽는다).
//  2. 이상적인 모델 응답(golden)을 앱 검증에 넣으면 30건 모두 맞는지 — 검증이 맞는 답을
//     해치지 않는가.
//  3. 이상적인 응답을 일부러 망가뜨려(날짜를 오늘 기준으로 계산, 시각·금액 지어내기, 없는 근거)
//     검증 없이 저장했을 때와 검증을 거쳤을 때 틀린 값이 몇 건 저장되는지 비교한다.
//  4. 온라인 응답(responses_*.json)이 있으면 같은 채점으로 점수를 출력한다.
//
// 기대값을 고치면 CHAT_EVAL_WRITE=1 flutter test test/chat_eval_test.dart 로 요청 파일을 다시 쓴다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/chat/data/chat_plan.dart';
import 'package:daily_app/features/chat/data/chat_text_parser.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

const _dir = '../docs/experiments/chat';

typedef Saved = ({
  String kind,
  String title,
  String date,
  String? time,
  int? amount,
});

Map<String, dynamic> _load() =>
    jsonDecode(File('$_dir/chat_cases.json').readAsStringSync())
        as Map<String, dynamic>;

ChatTranscript transcriptOf(Map<String, dynamic> c, DateTime now) {
  final t = parseChatText(c['raw'] as String, now: now);
  final me = c['me'] as String?;
  return me == null ? t : t.withMe(me);
}

List<Saved> validated(
  Map<String, dynamic> response,
  ChatTranscript t,
  DateTime now,
) => [
  for (final i in planFromChat(response, t, now: now).items)
    (
      kind: i.kind.name,
      title: i.title,
      date: i.date,
      time: i.time,
      amount: i.amount,
    ),
];

/// 검증 없이 모델이 준 값 그대로 저장했다면.
List<Saved> unvalidated(Map<String, dynamic> response, String today) => [
  for (final raw in (response['functions_called'] as List?) ?? const [])
    if (raw is Map)
      (() {
        final a = Map<String, dynamic>.from(raw['arguments'] as Map);
        final event = raw['name'] == 'chat_event';
        return (
          kind: event
              ? 'event'
              : (a['kind'] == 'income' ? 'income' : 'expense'),
          title: '${a['title'] ?? ''}',
          date: (a['date'] as String?) ?? today,
          time: event ? a['time'] as String? : null,
          amount: event ? null : (a['amount'] as num?)?.round(),
        );
      })(),
];

/// 기대 기록마다 맞음·틀림(같은 기록인데 값이 다름)·빠짐, 그리고 기대에 없는 군더더기.
({int correct, int wrong, int missing, int partial, int extra}) score(
  List<Map<String, dynamic>> expect,
  List<Saved> saved,
) {
  final left = [...saved];
  var correct = 0, wrong = 0, missing = 0, partial = 0;
  bool titleOk(Map<String, dynamic> e, Saved s) =>
      (e['title_any'] as List).any((w) => s.title.contains(w as String));
  bool valuesOk(Map<String, dynamic> e, Saved s) {
    final dates = e['date_any'] != null ? (e['date_any'] as List) : [e['date']];
    if (!dates.contains(s.date)) return false;
    if (e['kind'] == 'event') return s.time == e['time'];
    return s.amount == e['amount'];
  }

  for (final e in expect) {
    final same = left
        .where((s) => s.kind == e['kind'] && titleOk(e, s))
        .toList();
    final hit = same.where((s) => valuesOk(e, s)).firstOrNull;
    // 시각을 지워 종일로 둔 것은 틀린 값이 아니라 덜 채운 것이다.
    final allDay = same.where((s) {
      final dates = e['date_any'] != null
          ? (e['date_any'] as List)
          : [e['date']];
      return e['kind'] == 'event' && s.time == null && dates.contains(s.date);
    }).firstOrNull;
    if (hit != null) {
      correct++;
      left.remove(hit);
    } else if (allDay != null) {
      partial++;
      left.remove(allDay);
    } else if (same.isNotEmpty) {
      wrong++;
      left.remove(same.first);
    } else {
      // 제목이 달라도 같은 종류가 하나 남아 있으면 그 값으로 따진다.
      final any = left.where((s) => s.kind == e['kind']).firstOrNull;
      if (any != null && valuesOk(e, any)) {
        correct++;
        left.remove(any);
      } else if (any != null) {
        wrong++;
        left.remove(any);
      } else {
        missing++;
      }
    }
  }
  return (
    correct: correct,
    wrong: wrong,
    missing: missing,
    partial: partial,
    extra: left.length,
  );
}

/// 이상적인 응답을 망가뜨리는 방법들.
Map<String, Map<String, dynamic> Function(Map<String, dynamic>, String)>
corruptions = {
  // 상대 날짜를 대화한 날이 아니라 오늘 기준으로 계산했다.
  '날짜를 오늘 기준으로 계산': (call, today) {
    final a = Map<String, dynamic>.from(call['arguments'] as Map);
    final phrase = (a['date_phrase'] as String?) ?? '';
    final now = DateTime.parse(today);
    a['date'] = phrase.isEmpty
        ? today
        : extractKoreanDate(phrase, now: now) ?? a['date'] ?? today;
    return {...call, 'arguments': a};
  },
  // 대화에 없는 시각을 채웠다(종일 약속에 19:00, 시각이 있으면 한 시간 뒤).
  '대화에 없는 시각': (call, today) {
    if (call['name'] != 'chat_event') return call;
    final a = Map<String, dynamic>.from(call['arguments'] as Map);
    final t = a['time'] as String?;
    if (t == null) {
      a['time'] = '19:00';
    } else {
      final h = int.parse(t.split(':')[0]);
      a['time'] =
          '${((h + 1) % 24).toString().padLeft(2, '0')}:${t.split(':')[1]}';
    }
    return {...call, 'arguments': a};
  },
  // 대화에 없는 금액(천 원 더).
  '대화에 없는 금액': (call, today) {
    if (call['name'] != 'chat_money') return call;
    final a = Map<String, dynamic>.from(call['arguments'] as Map);
    a['amount'] = (a['amount'] as num) + 1000;
    return {...call, 'arguments': a};
  },
};

void main() {
  final data = _load();
  final today = data['today'] as String;
  final now = DateTime.parse(today);
  final cases = [
    for (final c in data['cases'] as List) Map<String, dynamic>.from(c as Map),
  ];

  test('30건 — 모든 대화를 메시지로 복원하고, 요청에는 이름이 없다', () {
    expect(cases.length, 30);
    final requests = <String, dynamic>{};
    for (final c in cases) {
      final t = transcriptOf(c, now);
      expect(t.messages, isNotEmpty, reason: c['id'] as String);
      expect(t.needsMe, isFalse, reason: c['id'] as String);
      final req = t.toRequest(today: today);
      for (final n in t.names) {
        expect(jsonEncode(req).contains(n), isFalse, reason: '${c['id']} $n');
      }
      requests[c['id'] as String] = req;
    }
    final file = File('$_dir/chat_transcripts.json');
    final body = '${const JsonEncoder.withIndent('  ').convert(requests)}\n';
    if (Platform.environment['CHAT_EVAL_WRITE'] == '1' || !file.existsSync()) {
      file.writeAsStringSync(body);
    }
    expect(
      file.readAsStringSync(),
      body,
      reason: '요청 파일이 낡았다 — CHAT_EVAL_WRITE=1 로 다시 쓴다',
    );
  });

  test('이상적인 응답은 검증을 거쳐도 30건 모두 맞다', () {
    final failed = <String>[];
    for (final c in cases) {
      final t = transcriptOf(c, now);
      final got = validated({'functions_called': c['golden']}, t, now);
      final s = score([
        for (final e in c['expect'] as List)
          Map<String, dynamic>.from(e as Map),
      ], got);
      if (s.wrong + s.missing + s.partial + s.extra > 0) {
        failed.add('${c['id']} $s $got');
      }
    }
    expect(failed, isEmpty);
  });

  test('망가뜨린 응답 — 검증 없이 저장하면 틀린 값, 검증을 거치면 틀린 값 0', () {
    final lines = <String>[];
    for (final MapEntry(key: name, value: corrupt) in corruptions.entries) {
      var rawWrong = 0, valWrong = 0, valMissing = 0, valPartial = 0, total = 0;
      for (final c in cases) {
        final golden = [
          for (final g in c['golden'] as List)
            Map<String, dynamic>.from(g as Map),
        ];
        if (golden.isEmpty) continue;
        final bad = {
          'functions_called': [for (final g in golden) corrupt(g, today)],
        };
        final expectList = [
          for (final e in c['expect'] as List)
            Map<String, dynamic>.from(e as Map),
        ];
        final t = transcriptOf(c, now);
        final r = score(expectList, unvalidated(bad, today));
        final v = score(expectList, validated(bad, t, now));
        total += expectList.length;
        rawWrong += r.wrong + r.extra;
        valWrong += v.wrong + v.extra;
        valMissing += v.missing;
        valPartial += v.partial;
      }
      lines.add(
        '$name: 기록 $total건 중 검증 없이 틀린 값 $rawWrong건 → 검증 후 틀린 값 $valWrong건(뺀 것 $valMissing건, 시각을 지운 것 $valPartial건)',
      );
      expect(valWrong, 0, reason: name);
      expect(rawWrong, greaterThan(0), reason: name);
    }
    // ignore: avoid_print
    print(lines.join('\n'));
  });

  test('온라인 응답이 있으면 점수를 출력한다', () {
    final files = Directory(_dir)
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last.startsWith('responses_'))
        .toList();
    for (final f in files) {
      final responses =
          jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final byType = <String, List<int>>{};
      var pass = 0;
      final misses = <String>[];
      for (final c in cases) {
        final resp = responses[c['id']] as Map<String, dynamic>?;
        if (resp == null) continue;
        final t = transcriptOf(c, now);
        final s = score([
          for (final e in c['expect'] as List)
            Map<String, dynamic>.from(e as Map),
        ], validated(resp, t, now));
        final ok = s.wrong + s.missing + s.partial + s.extra == 0;
        if (ok) {
          pass++;
        } else {
          misses.add('${c['id']} $s');
        }
        (byType[c['type'] as String] ??= [0, 0])
          ..[0] += ok ? 1 : 0
          ..[1] += 1;
      }
      // ignore: avoid_print
      print(
        '${f.uri.pathSegments.last}: $pass/${cases.length} '
        '${byType.entries.map((e) => '${e.key} ${e.value[0]}/${e.value[1]}').join(', ')}'
        '${misses.isEmpty ? '' : '\n  ${misses.join('\n  ')}'}',
      );
    }
  });

  test('날짜 키 형식', () => expect(ymd(now), today));
}

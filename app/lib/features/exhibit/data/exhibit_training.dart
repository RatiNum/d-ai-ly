import '../../../core/services/korean_datetime.dart' show flipAmPm;

/// 실패로 보는 결과 종류 — 저장한 것이 없어 정답을 사람이 붙여야 한다.
const _failedOutcomes = {
  'backendRejected',
  'offlineUnavailable',
  'offlineFallbackFailed',
  'gateDenied',
  'error',
};

/// 앱이 호출에 덧붙이는 내부 표시 — 학습 정답에는 넣지 않는다.
const _internalArgs = {'ampm_inferred'};

/// 전시 기록(이벤트 목록) → 학습·평가 후보 행.
///
/// 한 행 = 입력 한 건. 정정이 있으면 그것을 반영한 호출이 정답 후보다.
///   · confirmed — 고치지 않고 넘어갔다(정답일 가능성이 높지만 사람이 한 번 본다)
///   · corrected — 오전/오후·날짜·분류·끝 시각을 고쳤다(고친 값을 반영한 호출)
///   · undone    — 되돌렸다(무엇이 틀렸는지 모른다 → expected 없음, 사람이 붙인다)
///   · failed    — 저장한 것이 없다(되묻기·실패 → expected 없음)
///
/// 개인정보를 줄이려고 전화번호·이메일은 [maskPersonal] 로 가린다(내보낼 때).
List<Map<String, Object?>> exhibitTrainingRows(
  List<Map<String, Object?>> events, {
  bool mask = true,
}) {
  final fixes = <String, List<Map<String, Object?>>>{};
  for (final e in events) {
    if (e['type'] != 'fix') continue;
    final ref = e['ref'];
    if (ref is String) (fixes[ref] ??= []).add(e);
  }
  final rows = <Map<String, Object?>>[];
  for (final e in events) {
    if (e['type'] != 'input') continue;
    final id = e['id'] as String?;
    final mine = fixes[id] ?? const [];
    final calls = _cleanCalls(e['calls']);
    final outcome = '${e['outcome']}';
    final String status;
    List<Map<String, dynamic>>? expected;
    if (_failedOutcomes.contains(outcome) || calls.isEmpty) {
      status = 'failed';
    } else if (mine.any((f) => f['kind'] == 'undo')) {
      status = 'undone';
    } else if (mine.isNotEmpty) {
      status = 'corrected';
      expected = applyExhibitFixes(calls, mine, today: '${e['today']}');
    } else {
      status = 'confirmed';
      expected = calls;
    }
    String m(Object? s) => mask ? maskPersonal('${s ?? ''}') : '${s ?? ''}';
    rows.add({
      'id': id,
      'today': e['today'],
      'typed': m(e['typed']),
      'input': m(e['text']),
      'expected': expected == null ? null : _maskCalls(expected, mask),
      'status': status,
      'path': e['path'],
      'outcome': outcome,
      'raw': _maskCalls(_cleanCalls(e['raw']), mask),
      'fixes': [for (final f in mine) f['kind']],
    });
  }
  return rows;
}

/// 정정 기록을 호출 목록에 덧입힌다(원본은 건드리지 않는다).
List<Map<String, dynamic>> applyExhibitFixes(
  List<Map<String, dynamic>> calls,
  List<Map<String, Object?>> fixes, {
  required String today,
}) {
  final out = [
    for (final c in calls)
      {
        'name': c['name'],
        'arguments': Map<String, dynamic>.from(
          (c['arguments'] as Map?) ?? const {},
        ),
      },
  ];
  Map<String, dynamic> args(Map<String, dynamic> c) =>
      c['arguments'] as Map<String, dynamic>;
  for (final f in fixes) {
    switch (f['kind']) {
      case 'ampm':
        final fn = f['target'] == 'alarm' ? 'set_alarm' : 'add_calendar';
        for (final c in out) {
          final a = args(c);
          if (c['name'] != fn || a['time'] != f['from']) continue;
          a['time'] = f['to'];
          final end = a['end_time'];
          if (end is String) a['end_time'] = flipAmPm(end);
          break;
        }
      case 'move':
        final fn = f['target'] == 'expense' ? 'add_expense' : 'add_calendar';
        for (final c in out) {
          final a = args(c);
          if (c['name'] != fn) continue;
          final date = a['date'] ?? (fn == 'add_expense' ? today : null);
          if (date != f['from']) continue;
          a['date'] = f['to'];
          break;
        }
      case 'set_time':
        for (final c in out) {
          final a = args(c);
          if (c['name'] == 'add_calendar' && a['time'] == null) {
            a['time'] = f['to'];
            break;
          }
        }
      case 'clear_end':
        for (final c in out) {
          if (c['name'] == 'add_calendar' &&
              args(c).remove('end_time') != null) {
            break;
          }
        }
      case 'category':
        for (final c in out) {
          if (c['name'] != 'add_expense') continue;
          final a = args(c);
          if (a['category'] != f['from']) continue;
          final to = f['to'];
          if (to == null) {
            a.remove('category');
          } else {
            a['category'] = to;
          }
          break;
        }
    }
  }
  return out;
}

List<Map<String, dynamic>> _cleanCalls(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final c in raw)
      if (c is Map)
        {
          'name': c['name'],
          'arguments': {
            for (final MapEntry(:key, :value)
                in ((c['arguments'] as Map?) ?? const {}).entries)
              if (!_internalArgs.contains(key) && !'$key'.startsWith('_'))
                '$key': value,
          },
        },
  ];
}

List<Map<String, dynamic>> _maskCalls(
  List<Map<String, dynamic>> calls,
  bool mask,
) {
  if (!mask) return calls;
  return [
    for (final c in calls)
      {
        'name': c['name'],
        'arguments': {
          for (final MapEntry(:key, :value)
              in (c['arguments'] as Map<String, dynamic>).entries)
            key: value is String ? maskPersonal(value) : value,
        },
      },
  ];
}

final _phone = RegExp(r'0\d{1,2}[-.\s]?\d{3,4}[-.\s]?\d{4}');
final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+');

/// 전화번호·이메일을 가린다 — 관람객이 친 문장이 기기 밖으로 나갈 때만 쓴다.
String maskPersonal(String s) =>
    s.replaceAll(_email, '[이메일]').replaceAll(_phone, '[전화번호]');

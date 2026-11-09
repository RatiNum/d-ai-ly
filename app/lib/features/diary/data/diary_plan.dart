/// 하루 한 줄 일기 → 기록 후보(지출·수입·끝낸 할 일·일정·기분). 제안서 FR-21, 설계보고서
/// 2학기 기능 B.
///
/// 온라인은 서버 /parse 의 diary 모드(함수 5개, 되묻기 없음)를 부르고, 응답은 입력바와
/// 같은 날짜·시각 규칙(harmonizeBackendCalls)을 지난다. 서버에 닿지 못하면 기기에서
/// 조각마다 규칙 파서 + 기분 어휘 사전 + 완료 표현으로 같은 모양의 호출을 만든다.
/// 화면은 [DiaryPlan] 의 표시 문구만 보고 고른 번호를 돌려준다(인자는 여기서만 연다).
/// 일기 원문은 서버에 저장되지 않고, 기기의 상호작용 기록에만 남는다.
library;

import 'package:dio/dio.dart';

import '../../../core/network/backend_failure.dart';
import '../../../core/network/gate_denied.dart';
import '../../../core/services/expense_category.dart';
import '../../../core/services/korean_datetime.dart';
import '../../../core/services/rule_based_offline_llm.dart';
import '../../../core/services/verification_note.dart';
import '../../../core/utils/date_keys.dart';
import '../../input/data/backend_harmonizer.dart';

enum DiaryKind { expense, income, task, event, mood }

enum DiarySource { online, offline }

class DiaryItem {
  const DiaryItem(this.kind, this.label, {this.detail});

  final DiaryKind kind;

  /// '4,000원 김밥' · '헬스장 가기' · '10/3 09:00 회의 준비' · '2'(기분 단계).
  final String label;
  final String? detail;
}

class DiaryPlan {
  const DiaryPlan({
    required this.source,
    this.items = const [],
    this.calls = const [],
    this.notes = const [],
  });

  final DiarySource source;

  /// 보정 규칙이 남긴 기록(근거 보기). 호출 자리 없이 남는다.
  final List<VerificationNote> notes;

  DiaryPlan withNotes(List<VerificationNote> notes) =>
      DiaryPlan(source: source, items: items, calls: calls, notes: notes);

  /// [items] 와 [calls] 는 같은 순서·같은 길이.
  final List<DiaryItem> items;
  final List<Map<String, dynamic>> calls;

  List<Map<String, dynamic>> pick(Iterable<int> indexes) => [
    for (final i in indexes) calls[i],
  ];
}

/// 제목에 단서가 들어간 열린 태스크의 제목. 없으면 null.
typedef TaskMatcher = Future<String?> Function(String hint);

String _won(num amount) {
  final s = amount.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '$b원';
}

/// 함수 호출 → 표시 후보. 끝낸 할 일은 실제 태스크가 있을 때만 남기고(없으면 저장해도
/// 아무 일이 없으므로 보여 주지 않는다), 기분은 한 건만, 금액 0 이하는 버린다.
Future<DiaryPlan> planFromCalls(
  List<Map<String, dynamic>> calls, {
  required DiarySource source,
  required TaskMatcher matchTask,
}) async {
  final items = <DiaryItem>[];
  final kept = <Map<String, dynamic>>[];
  var moodSeen = false;
  for (final c in calls) {
    final args = Map<String, dynamic>.from(c['arguments'] as Map? ?? const {});
    switch (c['name']) {
      case 'add_expense' || 'add_income':
        final amount = num.tryParse('${args['amount']}') ?? 0;
        if (amount <= 0) continue;
        final what = (args['merchant'] ?? args['category'])?.toString();
        items.add(
          DiaryItem(
            c['name'] == 'add_expense' ? DiaryKind.expense : DiaryKind.income,
            [_won(amount), if (what != null && what.isNotEmpty) what].join(' '),
          ),
        );
      case 'complete_task':
        final hint = (args['task_hint'] as String?)?.trim() ?? '';
        final title = hint.isEmpty ? null : await matchTask(hint);
        if (title == null) continue;
        items.add(DiaryItem(DiaryKind.task, title));
      case 'add_calendar':
        final title = (args['title'] as String?)?.trim() ?? '';
        if (title.isEmpty) continue;
        final date = (args['date'] as String?)
            ?.replaceFirst(RegExp(r'^\d{4}-'), '')
            .replaceAll('-', '/');
        items.add(
          DiaryItem(
            DiaryKind.event,
            title,
            detail: [
              ?date,
              if (args['time'] is String) args['time'] as String,
            ].join(' '),
          ),
        );
      case 'record_mood':
        final level = int.tryParse('${args['level']}') ?? 0;
        if (moodSeen || level < 1 || level > 5) continue;
        moodSeen = true;
        items.add(
          DiaryItem(DiaryKind.mood, '$level', detail: args['note'] as String?),
        );
      default:
        continue;
    }
    kept.add({'name': c['name'], 'arguments': args});
  }
  return DiaryPlan(source: source, items: items, calls: kept);
}

/// 조각에서 기분 표현('좀 힘들다'·'피곤했지만'·'안 좋았다')만 떼고 나머지는 남긴다 —
/// '피곤했지만 보고서 끝냈다'의 끝낸 일, '너무 좋은 날 커피 5천원'의 지출이 산다.
String _stripMood(String segment) {
  var s = segment;
  for (final (_, pattern) in _moodLexicon) {
    final re = RegExp(pattern);
    for (var m = re.firstMatch(s); m != null; m = re.firstMatch(s)) {
      final span = _moodSpan(s, m);
      s = '${s.substring(0, span.start)} ${s.substring(span.end)}'.trim();
    }
  }
  return s.replaceAll(RegExp(r'\s+'), ' ');
}

/// 기분 어휘 사전 — 오프라인 경로의 record_mood. 센 표현부터 본다.
const _moodLexicon = <(int, String)>[
  (1, r'최악|우울|비참|슬펐|슬프|절망'),
  (5, r'최고|신났|신난|행복|너무 좋|완벽'),
  (2, r'힘들|지쳤|지친|피곤|짜증|속상|스트레스|별로'),
  (4, r'좋았|좋다|좋지|좋진|뿌듯|괜찮았|괜찮지|즐거|기뻤|기쁘|만족|상쾌'),
  (3, r'그저 그|무난|평범|그냥 그'),
];

/// 기분 단어 앞에 붙는 말 — 함께 떼어 낸다. '안·못·전혀·하나도'는 부정이다.
final _moodLead = RegExp(
  r'(?<!\S)(?:(?:기분|마음|하루)(?:이|은|는|도|가)?|좀|너무|진짜|정말|조금|많이|꽤|별로|전혀|하나도|안|못)\s+$',
);

/// 기분 단어 뒤의 부정 — '행복하지 않았다'·'좋지는 못했다'·'최고는 아니었다'.
/// '피곤했지만 못 갔다'의 '~지만'은 부정이 아니다.
final _moodNegTail = RegExp(r'\S*?(?:지|진)\s*(?:는|도)?\s*(?:않|못)|\S*\s+아니');

/// 기분 단어 [m] 이 든 표현의 범위 — 어절 전체와 앞의 '기분이·좀·안', 뒤의 '않았다'까지.
({int start, int end, bool negated}) _moodSpan(String text, RegExpMatch m) {
  bool space(int i) => text[i].trim().isEmpty;
  var start = m.start;
  while (start > 0 && !space(start - 1)) {
    start--;
  }
  var end = m.end;
  while (end < text.length && !space(end)) {
    end++;
  }
  // '안좋았다'처럼 붙여 쓴 부정.
  var negated = RegExp(r'^(안|못)$').hasMatch(text.substring(start, m.start));
  for (
    var lead = _moodLead.firstMatch(text.substring(0, start));
    lead != null;
    lead = _moodLead.firstMatch(text.substring(0, start))
  ) {
    final word = lead.group(0)!.trim();
    if (const {'안', '못', '전혀', '하나도'}.contains(word)) negated = true;
    start = lead.start;
  }
  // 부정 꼬리는 기분 단어가 끝나는 어절부터 본다('너무 좋지는 않았다').
  var last = m.end - 1;
  while (last > 0 && !space(last - 1)) {
    last--;
  }
  final tail = _moodNegTail.matchAsPrefix(text, last);
  if (tail != null) {
    negated = true;
    end = tail.end;
    while (end < text.length && !space(end)) {
      end++;
    }
  }
  return (start: start, end: end, negated: negated);
}

/// 일기 문장의 기분(1~5)과 그 이유 조각. 기분 표현이 없으면 null.
/// 부정된 기분은 뒤집는다 — '행복하지 않았다'·'안 좋았다'는 2, '안 힘들었다'는 3.
({int level, String note})? moodFromText(String text) {
  final segments = intentSegments(text);
  for (final (level, pattern) in _moodLexicon) {
    for (final seg in segments) {
      final m = RegExp(pattern).firstMatch(seg);
      if (m == null) continue;
      final span = _moodSpan(seg, m);
      // 이유: 기분 단어가 든 조각(쉼표·'~고' 경계)에서 기분 표현 앞까지.
      final note = seg.substring(0, span.start).trim();
      return (
        level: span.negated ? (level >= 4 ? 2 : 3) : level,
        note: note.isEmpty ? seg.substring(span.start, span.end).trim() : note,
      );
    }
  }
  return null;
}

/// '헬스 다녀왔고' · '영어 단어 외웠다' · '보고서 끝냈다' → 활동 명사. 없으면 null.
/// '운동 안 했다'·'헬스 못 다녀왔다'·'하지 못했다'처럼 부정이면 끝낸 일이 아니다(null).
String? completedActivity(String segment) {
  final m = RegExp(
    r'([가-힣A-Za-z0-9 ]{1,20}?)\s*(다녀왔|갔다 왔|갔다왔|끝냈|마쳤|완료했|외웠|읽었|했다|했고|했어)',
  ).firstMatch(segment);
  if (m == null) return null;
  if (RegExp(r'(?:^|\s|지)(?:안|못)\s*$').hasMatch(m.group(1)!)) return null;
  final words = m
      .group(1)!
      .trim()
      .split(RegExp(r'\s+'))
      .where(
        (w) => !RegExp(
          r'^(오늘|어제|아침|점심|저녁|밤|에는|엔|에|은|는|도|그리고|좀|다|겨우|드디어|안|못|별로)$',
        ).hasMatch(w),
      )
      .map((w) => w.replaceAll(RegExp(r'(엔|에는|에|을|를|은|는|도)$'), ''))
      .where((w) => w.isNotEmpty)
      .toList();
  return words.isEmpty ? null : words.last;
}

/// 기기만으로 일기 → 호출(서버에 닿지 못할 때). 조각마다 규칙 파서와 완료 표현을 보고,
/// 문장 전체에서 기분을 한 번 본다. 과거 일이 일정이 되지 않게, 날짜·시각이 있어도
/// 완료·지출 표현이 있는 조각은 일정으로 만들지 않고, 오늘 이전 날짜의 일정도 버린다
/// ('어제 영화 보고' 조각은 동사가 없어 규칙 파서가 어제 일정으로 읽는다). 지출 날짜는
/// 서버 응답과 같은 조각 규칙([harmonizeDiaryCalls])을 따른다.
Future<List<Map<String, dynamic>>> offlineDiaryCalls(
  String text, {
  RuleBasedOfflineLlm rules = const RuleBasedOfflineLlm(),
  DateTime? now,
}) async {
  final base = now ?? DateTime.now();
  final today = ymd(base);
  // 규칙 파서의 '어제'도 같은 기준일로 푼다 — 시계가 둘이면 기준일 다음 날에
  // '어제 영화'가 기준일과 같아져 과거 거르기를 빠져나간다(10-03 테스트에서 드러남).
  if (now != null && rules.now == null) rules = RuleBasedOfflineLlm(now: now);
  // 오늘 날짜면 시각까지 본다 — '어제 밤 1시'는 오늘 01:00 이라 날짜만 보면 남았다.
  final nowHm =
      '${base.hour.toString().padLeft(2, '0')}:'
      '${base.minute.toString().padLeft(2, '0')}';
  bool notPast(Map<String, dynamic> c) {
    final args = c['arguments'] as Map?;
    final date = args?['date'];
    if (date is! String) return true;
    final byDate = date.compareTo(today);
    if (byDate != 0) return byDate > 0;
    final time = args?['time'];
    return time is! String || time.compareTo(nowHm) >= 0;
  }

  final segments = intentSegments(text);
  final dates = _segmentDates(segments, base);
  final out = <Map<String, dynamic>>[];
  for (var i = 0; i < segments.length; i++) {
    // 기분 표현('좀 힘들다')은 떼고 본다 — 남기면 잡담으로 보여 일정이 사라진다.
    final seg = _stripMood(segments[i]);
    if (seg.isEmpty) continue;
    final spent = !_notSpent.hasMatch(seg);
    final activity = completedActivity(seg);
    final calls = await rules.parse(seg);
    final money = [
      for (final c in calls)
        if (c['name'] == 'add_income' || (c['name'] == 'add_expense' && spent))
          _withDiaryDate(
            c,
            dates[i] ?? (c['arguments'] as Map)['date'] as String?,
            base,
          ),
    ];
    final amount = spent ? extractKoreanAmount(seg) : null;
    if (money.isNotEmpty) {
      out.addAll(money);
    } else if (amount != null) {
      // 일기의 금액은 동사가 없어도 쓴 돈이다('점심에 김밥 4천원').
      out.add({
        'name': 'add_expense',
        'arguments': {
          'amount': amount,
          'merchant': ?_diaryMerchant(seg),
          'date': ?_spentOn(dates[i], base),
        },
      });
    } else if (activity != null) {
      out.add({
        'name': 'complete_task',
        'arguments': {'task_hint': activity},
      });
    } else {
      out.addAll(
        calls.where((c) => c['name'] == 'add_calendar').where(notPast),
      );
    }
  }
  final mood = moodFromText(text);
  if (mood != null) {
    out.add({
      'name': 'record_mood',
      'arguments': {'level': mood.level, 'note': mood.note},
    });
  }
  // 분류는 입력바의 기기 경로와 같은 낱말 규칙으로 채운다.
  return fillExpenseCategories(out, text);
}

/// 아낀 돈·쓰지 않은 돈 — 지출이 아니다('택시 안 타고 3천원 아꼈다').
final _notSpent = RegExp(r'아꼈|아끼|아낀|아낌|절약|굳었|굳혔|안\s?썼|안\s?샀|안\s?냈|안\s?씀');

final _amountWord = RegExp(r'\d|^만$|^[일이삼사오육칠팔구십백천만]+원');
final _quantityWord = RegExp(
  r'^(?:한|두|세|네|다섯|여섯)$|^(?:\d+|한|두|세|네)?(?:줄|잔|개|명|권|병|그릇|인분|장|판|봉지|캔)(?:에|을|를|씩)?$',
);
final _timeWord = RegExp(
  r'^(?:오늘|어제|그제|그저께|아침|점심|저녁|밤|새벽|낮|오전|오후)(?:에|엔|에는|은|는|도|부터)?$',
);
final _predicateWord = RegExp(
  r'(?:었|았|였|했|셨|썼|샀|냈|왔|갔|봤|줬|탔|웠|렸|겼|꼈|켰)(?:다|어|어요|음|네|지|고|서|는데|더니)?$|'
  r'^(?:먹|마시|마셔|사|타|하)(?:고|서|며|음)$|^(?:먹음|마심|씀|삼|냄)$',
);

/// 동사 없는 일기 금액의 사용처 — 'OO에서', 아니면 금액 바로 앞(없으면 뒤)의 낱말.
/// 때 말('점심에')·동사('먹었다')·수량('한 줄')은 사용처가 아니다. 모르면 null.
String? _diaryMerchant(String seg) {
  final at = RegExp(r'([가-힣A-Za-z0-9]+)\s*에서').firstMatch(seg);
  if (at != null) return at.group(1);
  final words = seg.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final money = words.indexWhere(_amountWord.hasMatch);
  if (money < 0) return null;
  String? pick(Iterable<String> candidates) {
    for (final w in candidates) {
      if (_amountWord.hasMatch(w) || _quantityWord.hasMatch(w)) continue;
      if (_timeWord.hasMatch(w) || _predicateWord.hasMatch(w)) return null;
      return w.replaceAll(RegExp(r'(?<=.)(을|를)$'), '');
    }
    return null;
  }

  return pick(words.take(money).toList().reversed) ??
      pick(words.skip(money + 1));
}

/// 조각마다의 날짜 — 날짜 말이 하나면 그 날, 없으면 앞 조각을 따른다('어제 영화 보고,
/// 팝콘 6천원'의 팝콘은 어제). 날짜 말이 여럿이라 고를 수 없는 조각은 null.
List<String?> _segmentDates(List<String> segments, DateTime now) {
  final out = <String?>[];
  String? prev;
  for (final seg in segments) {
    final n = countKoreanDateExprs(seg);
    final date =
        (n == 1 ? extractKoreanDate(seg, now: now) : null) ??
        relativeToPrevDate(seg, prev) ??
        (n == 0 ? prev : null);
    out.add(date);
    prev = date ?? prev;
  }
  return out;
}

/// 일기의 지출은 이미 쓴 돈이다 — 미래 날짜는 버려 오늘로 둔다.
String? _spentOn(String? date, DateTime now) =>
    date != null && date.compareTo(ymd(now)) <= 0 ? date : null;

/// 지출·수입 호출의 날짜를 [date] 로 둔다(지출은 [_spentOn]). null 이면 오늘.
Map<String, dynamic> _withDiaryDate(
  Map<String, dynamic> call,
  String? date,
  DateTime now,
) {
  final args = Map<String, dynamic>.from(call['arguments'] as Map? ?? const {});
  final kept = call['name'] == 'add_expense' ? _spentOn(date, now) : date;
  if (kept == null) {
    args.remove('date');
  } else {
    args['date'] = kept;
  }
  return {'name': call['name'], 'arguments': args};
}

/// 서버 일기 응답에 날짜·시각 규칙을 입힌다 — 호출마다 자기 조각의 문맥으로.
///
/// 입력바용 harmonizeBackendCalls 는 '날짜 표현이 하나면 모든 일정·지출이 그 날'로
/// 맞추는데, 일기에서는 틀린다('점심에 김밥 4천원 … 내일 9시 회의'의 지출은 오늘이다).
/// 그래서 일정은 제목이 든 조각만으로 단일 호출 규칙을 지나게 하고, 지출·수입은 금액
/// (없으면 상호·분류)이 든 조각의 날짜를 쓴다 — 날짜 말이 없으면 앞 조각을 따르고,
/// 지출의 미래 날짜는 오늘로. 상호가 문장에 그대로 없어도 같은 규칙을 지난다.
/// 일정은 기기 경로처럼 지난 날짜면 버리고, 미래(또는 날짜 없는) 일정을 일기의 지난
/// 날짜 말('어제')로 옮기지 않는다.
///
/// [notes] 를 주면 일정의 보정 기록을 거기에 더한다(근거 보기). 일기는 고른 것만
/// 저장하므로 기록은 호출 자리 없이(call: null) 남긴다.
List<Map<String, dynamic>> harmonizeDiaryCalls(
  List<Map<String, dynamic>> calls,
  String text, {
  DateTime? now,
  List<VerificationNote>? notes,
}) {
  final base = now ?? DateTime.now();
  final today = ymd(base);
  bool past(Object? date) => date is String && date.compareTo(today) < 0;
  final segments = intentSegments(text);
  final dates = _segmentDates(segments, base);
  int? segmentOf(String? key) {
    if (key == null || key.isEmpty) return null;
    final norm = key.replaceAll(' ', '');
    final i = segments.indexWhere((s) => s.replaceAll(' ', '').contains(norm));
    return i < 0 ? null : i;
  }

  int? moneySegmentOf(Map<String, dynamic> args) {
    final amount = num.tryParse('${args['amount']}')?.round();
    final i = amount == null
        ? -1
        : segments.indexWhere((s) => koreanAmountValues(s).contains(amount));
    if (i >= 0) return i;
    return segmentOf((args['merchant'] ?? args['category'])?.toString());
  }

  final out = <Map<String, dynamic>>[];
  for (final c in calls) {
    switch (c['name']) {
      case 'add_calendar':
        final i = segmentOf((c['arguments'] as Map?)?['title'] as String?);
        final harmonized = harmonizeBackendCallsWithNotes(
          [c],
          i == null ? text : segments[i],
          now: base,
        );
        notes?.addAll(harmonized.notes.map((n) => n.at(null)));
        final fixed = harmonized.calls.single;
        final args = Map<String, dynamic>.from(fixed['arguments'] as Map);
        final before = (c['arguments'] as Map?)?['date'];
        if (past(args['date']) && !past(before)) {
          if (before is String) {
            args['date'] = before;
          } else {
            args.remove('date');
          }
        }
        if (past(args['date'])) continue; // 지난 일은 일정이 아니다
        out.add({...fixed, 'arguments': args});
      case 'add_expense' || 'add_income':
        final args = Map<String, dynamic>.from(
          c['arguments'] as Map? ?? const {},
        );
        final i = moneySegmentOf(args);
        // 조각을 못 찾으면 문장에 날짜 말이 있을 때만 서버 날짜를 믿는다.
        final date = i != null
            ? dates[i]
            : countKoreanDateExprs(text) > 0
            ? args['date'] as String?
            : null;
        out.add(
          _withDiaryDate({'name': c['name'], 'arguments': args}, date, base),
        );
      default:
        out.add(c);
    }
  }
  return out;
}

/// 일기 → 계획. [serverParse] 가 닿지 못함(isBackendUnreachable)이나 게이트 거부(402)로
/// 실패하면 기기 경로.
Future<DiaryPlan> analyzeDiary(
  String text, {
  required Future<Map<String, dynamic>> Function(String text) serverParse,
  required bool online,
  required TaskMatcher matchTask,
  RuleBasedOfflineLlm rules = const RuleBasedOfflineLlm(),
  DateTime? now,
}) async {
  if (online) {
    try {
      final r = await serverParse(text);
      if (r['success'] == true) {
        final funcs = [
          for (final f in (r['functions_called'] as List?) ?? const [])
            Map<String, dynamic>.from(f as Map),
        ];
        final notes = <VerificationNote>[];
        final plan = await planFromCalls(
          harmonizeDiaryCalls(funcs, text, now: now, notes: notes),
          source: DiarySource.online,
          matchTask: matchTask,
        );
        return plan.withNotes(notes);
      }
    } on DioException catch (e) {
      // 한도·요금제 거부(402)도 기기 경로로 — 입력바와 같다(강등 판정은 402 를 모른다).
      if (GateDenied.tryParse(e) == null && !isBackendUnreachable(e)) rethrow;
    }
  }
  return planFromCalls(
    await offlineDiaryCalls(text, rules: rules, now: now),
    source: DiarySource.offline,
    matchTask: matchTask,
  );
}

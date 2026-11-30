/// 서버가 찾은 대화 후보(chat_event / chat_money) → 앱이 검증한 저장 후보.
///
/// 앱의 약속은 대화에서도 같다 — 모델은 무엇이 약속이고 누가 낸 돈인지 해석하고, 저장할
/// 값은 앱이 근거 메시지와 맞대어 책임진다.
///   · 날짜: 모델이 계산한 날짜 대신, 모델이 옮겨 적은 날짜 말(date_phrase)을 근거 메시지가
///     오간 날 기준으로 기기 규칙이 다시 계산한다. 대화에 없는 날짜 말은 쓰지 않는다.
///   · 시각: 근거 메시지 본문에 있는 시각만. 없으면 지우고 종일로 둔다(보낸 시각은 약속
///     시각이 아니다).
///   · 금액: 근거 메시지에 적힌 금액이거나, 적힌 총액을 적힌 인원으로 나눈 몫만.
/// 화면은 이 결과의 문구만 보여 주고, 고른 번호의 호출만 저장한다.
library;

import 'package:flutter/foundation.dart';

import '../../../core/services/expense_category.dart';
import '../../../core/services/korean_datetime.dart';
import '../../../core/utils/date_keys.dart';
import '../../input/data/input_normalizer.dart';
import 'chat_transcript.dart';

enum ChatItemKind { event, expense, income }

enum ChatNoteKind {
  /// 날짜 말 [a] 를 [b] 날짜 기준으로 계산했다.
  dateFromPhrase,

  /// 날짜 말이 없어 근거 메시지가 오간 날 [b] 로 두었다.
  dateIsMessageDay,

  /// 대화에 날짜 구분선이 없어 [b](오늘 또는 고른 날)를 기준으로 삼았다.
  baseDayAssumed,

  /// 날짜 말 [a] 를 기기 규칙으로 계산하지 못해 모델의 날짜를 썼다.
  dateFromModel,

  /// 모델이 넣은 시각 [a] 가 근거 메시지에 없어 지웠다.
  timeRemoved,

  /// 총액 [a] 를 [b] 명으로 나눈 몫이다.
  shareComputed,
}

@immutable
class ChatNote {
  const ChatNote(this.kind, [this.a, this.b]);
  final ChatNoteKind kind;
  final String? a;
  final String? b;

  @override
  bool operator ==(Object other) =>
      other is ChatNote && other.kind == kind && other.a == a && other.b == b;

  @override
  int get hashCode => Object.hash(kind, a, b);

  @override
  String toString() => 'ChatNote(${kind.name} $a $b)';
}

@immutable
class ChatPlanItem {
  const ChatPlanItem({
    required this.kind,
    required this.title,
    required this.date,
    required this.evidence,
    required this.call,
    this.time,
    this.amount,
    this.category,
    this.notes = const [],
  });

  final ChatItemKind kind;
  final String title;
  final String date;
  final String? time;
  final int? amount;
  final String? category;

  /// 근거 메시지 번호(대화 순서).
  final List<int> evidence;
  final List<ChatNote> notes;

  /// 저장할 호출(add_calendar / add_expense / add_income).
  final Map<String, dynamic> call;
}

@immutable
class ChatPlan {
  const ChatPlan({
    this.items = const [],
    this.droppedAmount = 0,
    this.droppedDate = 0,
    this.message,
  });

  final List<ChatPlanItem> items;

  /// 대화에 적힌 금액과 맞지 않아 버린 돈 후보 수.
  final int droppedAmount;

  /// 날짜를 정할 수 없어 버린 일정 후보 수.
  final int droppedDate;
  final String? message;

  List<Map<String, dynamic>> pick(Iterable<int> indexes) => [
    for (final i in indexes) items[i].call,
  ];
}

String _squash(String s) => s.replaceAll(RegExp(r'\s+'), '');

DateTime _parseYmd(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

bool _isYmd(Object? s) =>
    s is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);

/// 근거 메시지 본문에 있는 시각들 — (시 % 12, 분). 오전/오후는 모델이 대화 맥락으로
/// 고른 것을 따르되, 시와 분은 본문에 있어야 한다.
Set<(int, int)> _clockMentions(String text) {
  final out = <(int, int)>{};
  final t = normalizeKoreanHours(text);
  for (final m in RegExp(
    r'(\d{1,2})\s*시(?!간)\s*(반|(\d{1,2})\s*분)?',
  ).allMatches(t)) {
    final h = int.parse(m.group(1)!);
    if (h > 24) continue;
    final min = m.group(2) == '반'
        ? 30
        : m.group(3) != null
        ? int.parse(m.group(3)!)
        : 0;
    out.add((h % 12, min));
  }
  for (final m in RegExp(r'(?<!\d)(\d{1,2}):(\d{2})(?!\d)').allMatches(t)) {
    out.add((int.parse(m.group(1)!) % 12, int.parse(m.group(2)!)));
  }
  return out;
}

/// 근거 메시지에 적힌 금액들(원).
Set<int> _amountMentions(String text) {
  final out = <int>{...koreanAmountValues(text)};
  for (final line in text.split('\n')) {
    final bare = bareKoreanAmount(line);
    if (bare != null) out.add(bare);
  }
  return out;
}

/// '6만원 3명', '3빵', 'N분의 1' 처럼 인원이 적혀 있는가.
bool _mentionsHeadcount(String text, int n) =>
    RegExp('(?<!\\d)$n\\s*(명|빵|분의\\s*1|으로\\s*나|로\\s*나|등분)').hasMatch(text);

/// 대화 후보 → 계획. [baseDay] 는 날짜 구분선이 없는 대화의 기준 날짜(사용자가 고른 날,
/// 없으면 오늘).
/// 그 메시지가 오간 날을 가리키는 말('방금 보냈어', '아까', '이따 봐').
final _sameDay = RegExp(
  r'^(?:방금|아까|지금|금방|좀\s*전|조금\s*전|좀\s*이따가?|이따가?|오늘)'
  r'(?:\s*(?:에|에는|은|는))?$',
);

ChatPlan planFromChat(
  Map<String, dynamic> response,
  ChatTranscript transcript, {
  DateTime? now,
  String? baseDay,
}) {
  final today = now ?? DateTime.now();
  final base = baseDay ?? ymd(today);
  // 대화도 입력창과 같은 정규화를 거쳐 읽는다('낼'·'담주 금욜'·'세 시'·'만오천원').
  final normalized = {
    for (final m in transcript.messages) m.index: normalizeKoreanInput(m.text),
  };
  final allText = _squash(transcript.messages.map((m) => m.text).join('\n'));
  final allNorm = _squash(normalized.values.join('\n'));
  bool inChat(String phrase) =>
      allText.contains(_squash(phrase)) ||
      allNorm.contains(_squash(normalizeKoreanInput(phrase)));
  final items = <ChatPlanItem>[];
  final seen = <String>{};
  var droppedAmount = 0;
  var droppedDate = 0;

  for (final raw in (response['functions_called'] as List?) ?? const []) {
    final call = Map<String, dynamic>.from(raw as Map);
    final name = call['name'];
    if (name != 'chat_event' && name != 'chat_money') continue;
    final args = Map<String, dynamic>.from(
      call['arguments'] as Map? ?? const {},
    );
    final evidence = <int>[
      for (final e in (args['evidence'] as List?) ?? const [])
        if (e is num && transcript.at(e.toInt()) != null) e.toInt(),
    ]..sort();
    if (evidence.isEmpty) continue;
    final msgs = [for (final i in evidence) transcript.at(i)!];
    final evText = msgs.map((m) => normalized[m.index]!).join('\n');
    final notes = <ChatNote>[];

    // 기준 날짜: 근거 메시지 중 마지막 메시지가 오간 날.
    final days = [
      for (final m in msgs)
        if (m.day != null) m.day!,
    ]..sort();
    final ref = days.isEmpty ? base : days.last;
    if (days.isEmpty) {
      notes.add(ChatNote(ChatNoteKind.baseDayAssumed, null, ref));
    }
    final refDate = _parseYmd(ref);

    // 날짜
    final phrase = (args['date_phrase'] as String?)?.trim() ?? '';
    String? date;
    if (phrase.isNotEmpty && inChat(phrase)) {
      final p = normalizeKoreanInput(phrase);
      date = _sameDay.hasMatch(p)
          ? ref
          : extractKoreanDate(p, now: refDate) ?? _bareDay(p, refDate);
      if (date != null) {
        notes.add(ChatNote(ChatNoteKind.dateFromPhrase, phrase, ref));
      } else if (_isYmd(args['date'])) {
        date = args['date'] as String;
        notes.add(ChatNote(ChatNoteKind.dateFromModel, phrase));
      }
    }
    if (date == null && (phrase.isEmpty || !inChat(phrase))) {
      // 날짜 말이 없다 — 그날 이야기한 약속('7시에 보자')이거나 그날 오간 돈.
      date = ref;
      notes.add(ChatNote(ChatNoteKind.dateIsMessageDay, null, ref));
    }
    if (date == null) {
      droppedDate++;
      continue;
    }

    if (name == 'chat_event') {
      final title = (args['title'] as String?)?.trim() ?? '';
      if (title.isEmpty) continue;
      String? time = args['time'] is String
          ? (args['time'] as String).trim()
          : null;
      if (time != null && !RegExp(r'^\d{1,2}:\d{2}$').hasMatch(time)) {
        time = null;
      }
      if (time != null) {
        final p = time.split(':').map(int.parse).toList();
        if (!_clockMentions(evText).contains((p[0] % 12, p[1]))) {
          notes.add(ChatNote(ChatNoteKind.timeRemoved, time));
          time = null;
        } else {
          time =
              '${p[0].toString().padLeft(2, '0')}:${p[1].toString().padLeft(2, '0')}';
        }
      }
      final key = 'e|${_squash(title)}|$date';
      if (!seen.add(key)) continue;
      items.add(
        ChatPlanItem(
          kind: ChatItemKind.event,
          title: title,
          date: date,
          time: time,
          evidence: evidence,
          notes: notes,
          call: {
            'name': 'add_calendar',
            'arguments': {'title': title, 'date': date, 'time': ?time},
          },
        ),
      );
    } else {
      final amountRaw = args['amount'];
      final amount = amountRaw is num
          ? amountRaw.round()
          : int.tryParse('$amountRaw');
      if (amount == null || amount <= 0) {
        droppedAmount++;
        continue;
      }
      final mentioned = _amountMentions(evText);
      if (!mentioned.contains(amount)) {
        // 적힌 총액을 적힌 인원으로 나눈 몫인가.
        final total = mentioned.where(
          (v) =>
              v % amount == 0 &&
              v ~/ amount >= 2 &&
              v ~/ amount <= 20 &&
              _mentionsHeadcount(evText, v ~/ amount),
        );
        if (total.isEmpty) {
          droppedAmount++;
          continue;
        }
        notes.add(
          ChatNote(
            ChatNoteKind.shareComputed,
            '${total.first}',
            '${total.first ~/ amount}',
          ),
        );
      }
      final income = args['kind'] == 'income';
      final title = (args['title'] as String?)?.trim() ?? '';
      final category = (args['category'] as String?)?.trim().isNotEmpty == true
          ? (args['category'] as String).trim()
          : income
          ? null
          : guessExpenseCategory(title.isEmpty ? evText : title);
      final key = '${income ? 'i' : 'x'}|$amount|$date|${_squash(title)}';
      if (!seen.add(key)) continue;
      items.add(
        ChatPlanItem(
          kind: income ? ChatItemKind.income : ChatItemKind.expense,
          title: title.isEmpty ? (category ?? '') : title,
          date: date,
          amount: amount,
          category: category,
          evidence: evidence,
          notes: notes,
          call: income
              ? {
                  'name': 'add_income',
                  'arguments': {
                    'amount': amount,
                    'category': ?category,
                    'date': date,
                  },
                }
              : {
                  'name': 'add_expense',
                  'arguments': {
                    'amount': amount,
                    'category': ?category,
                    if (title.isNotEmpty) 'merchant': title,
                    'date': date,
                  },
                },
        ),
      );
    }
  }
  return ChatPlan(
    items: items,
    droppedAmount: droppedAmount,
    droppedDate: droppedDate,
    message: response['message'] as String?,
  );
}

/// '20일', '20일날' 처럼 날만 적힌 말 — 기준 날짜의 그 달, 이미 지났으면 다음 달.
String? _bareDay(String phrase, DateTime ref) {
  final m = RegExp(r'^(\d{1,2})\s*일').firstMatch(phrase.trim());
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  if (d < 1 || d > 31) return null;
  var date = DateTime(ref.year, ref.month, d);
  if (date.month != ref.month) return null;
  if (date.isBefore(ref)) date = DateTime(ref.year, ref.month + 1, d);
  return ymd(date);
}

/// 두 제목이 같은 기록을 가리키는가 — 붙여 넣기와 스크린샷이 같은 약속을 '강남역 약속'과
/// '강남역 저녁'처럼 다르게 부를 수 있어, 두 글자 이상 같은 낱말이 있으면 같은 것으로 본다.
bool _sameTitle(String a, String b) {
  final sa = _squash(a), sb = _squash(b);
  if (sa.isEmpty || sb.isEmpty) return true;
  if (sa.contains(sb) || sb.contains(sa)) return true;
  final words = {
    for (final w in a.split(RegExp(r'\s+')))
      if (w.length >= 2) w,
  };
  return b.split(RegExp(r'\s+')).any((w) => w.length >= 2 && words.contains(w));
}

/// 이미 저장된 기록과 겹치는 후보의 번호. 같은 대화를 다시 넣었을 때(전시에서 관람객마다)
/// 같은 약속·지출이 쌓이지 않게 미리보기가 이것들을 '이미 있어요'로 두고 선택을 푼다.
///   · 일정: 같은 날, 같은 시각(둘 다 종일이어도 같음), 제목이 같은 것을 가리킴
///   · 지출·수입: 같은 날, 같은 금액
/// [events] 는 calendar 행, [expenses]·[incomes] 는 expenses·incomes 행(필요한 날짜·달만).
Set<int> existingItems(
  ChatPlan plan, {
  List<Map<String, dynamic>> events = const [],
  List<Map<String, dynamic>> expenses = const [],
  List<Map<String, dynamic>> incomes = const [],
}) {
  final out = <int>{};
  for (var i = 0; i < plan.items.length; i++) {
    final e = plan.items[i];
    switch (e.kind) {
      case ChatItemKind.event:
        if (events.any(
          (r) =>
              r['date'] == e.date &&
              (r['time'] as String?) == e.time &&
              _sameTitle('${r['title'] ?? ''}', e.title),
        )) {
          out.add(i);
        }
      case ChatItemKind.expense || ChatItemKind.income:
        final rows = e.kind == ChatItemKind.expense ? expenses : incomes;
        if (rows.any(
          (r) =>
              (r['date'] as String?)?.startsWith(e.date) == true &&
              (r['amount'] as num?)?.round() == e.amount,
        )) {
          out.add(i);
        }
    }
  }
  return out;
}

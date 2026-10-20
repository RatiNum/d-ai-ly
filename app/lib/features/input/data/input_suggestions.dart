import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'clarification.dart' show leadingDatePhrase;

/// 다시 쓸 만한 지난 입력 하나 — 입력바의 최근·자주 쓰는 입력 칩.
@immutable
class InputSuggestion {
  const InputSuggestion({
    required this.text,
    required this.kind,
    required this.score,
  });

  /// 칩에 보이고 그대로 보내는 문장(앞의 날짜 말을 뗀 꼴).
  final String text;

  /// 'expense' | 'task' | 'mood' | 'event' — 탭에 맞는 것을 앞에 둔다.
  final String kind;

  /// 빈도 × 최근성(오래될수록 반감).
  final double score;

  /// 같은 제안인지 가르는 열쇠 — 띄어쓰기·대소문자만 다른 문장은 하나다.
  String get key => suggestionKey(text);
}

String suggestionKey(String text) =>
    text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// 기기 상호작용 기록 → 다시 쓸 만한 입력의 순위.
///
/// 모든 계산이 기기 안에서 끝난다(기록도 기기에만 있다). 고르는 기준:
///   · 입력바에서 저장까지 간 기록만(source 'backend'·'on_device'). 정정·일기는 뺀다.
///   · 호출 하나짜리 지출·할 일 완료·기분·반복 없는 일정 — 되묻기로 끝났거나 여러 일이
///     섞인 문장은 그대로 다시 보내면 안 되는 문장이다.
///   · 앞의 날짜 말을 뗀다('어제 커피 4500' → '커피 4500'). 다시 보내면 오늘 일이 된다.
///   · 같은 문장은 하나로 모으고, 횟수에 최근성(반감기 [halfLife])을 곱해 센다.
///   · 숨긴 제안([hidden] 의 열쇠)은 뺀다.
List<InputSuggestion> rankSuggestions(
  Iterable<Map<String, Object?>> rows, {
  required DateTime now,
  Set<String> hidden = const {},
  Duration halfLife = const Duration(days: 14),
}) {
  final acc = <String, ({String text, String kind, double score})>{};
  for (final r in rows) {
    final kind = repeatableKindOf(r);
    if (kind == null) continue;
    final text = normalizeSuggestionText(r['input_text'] as String? ?? '');
    if (text == null) continue;
    final key = suggestionKey(text);
    if (hidden.contains(key)) continue;
    final at = DateTime.tryParse(r['occurred_at'] as String? ?? '');
    final age = at == null ? halfLife * 2 : now.difference(at);
    final weight = math
        .pow(0.5, math.max(0, age.inMinutes) / halfLife.inMinutes)
        .toDouble();
    final prev = acc[key];
    // 기록은 최근 것부터 온다 — 먼저 본 문장(가장 최근 꼴)을 보여 준다.
    acc[key] = (
      text: prev?.text ?? text,
      kind: prev?.kind ?? kind,
      score: (prev?.score ?? 0) + weight,
    );
  }
  final out = [
    for (final v in acc.values)
      InputSuggestion(text: v.text, kind: v.kind, score: v.score),
  ]..sort((a, b) => b.score.compareTo(a.score));
  return out;
}

/// 지금 탭에 맞는 종류를 앞으로(가계부 → 지출, 목표 → 할 일 완료, 캘린더 → 일정).
List<InputSuggestion> suggestionsForTab(
  List<InputSuggestion> ranked,
  String tab, {
  int limit = 5,
}) {
  final prefer = switch (tab) {
    'expenses' => 'expense',
    'goals' => 'task',
    'calendar' => 'event',
    _ => null,
  };
  if (prefer == null) return ranked.take(limit).toList();
  return [
    ...ranked.where((s) => s.kind == prefer),
    ...ranked.where((s) => s.kind != prefer),
  ].take(limit).toList();
}

/// 치는 중인 말을 이어 줄 제안 — 그 말로 시작하는 가장 높은 순위의 문장.
///
/// 앞에 날짜 말을 쳤으면('어제 커') 그 뒤만 맞춰 보고 날짜 말은 살린다('어제 커피 4500').
/// 돌려주는 [completion] 은 입력창에 채울 문장 전체다. 칠 말이 더 없으면 null.
({String completion, InputSuggestion suggestion})? bestPrefixMatch(
  List<InputSuggestion> ranked,
  String typed,
) {
  final t = typed.trimLeft();
  if (t.isEmpty) return null;
  final lead = leadingDatePhrase.firstMatch(t);
  final head = lead == null ? '' : '${t.substring(0, lead.end).trim()} ';
  final rest = lead == null ? t : t.substring(lead.end).trimLeft();
  if (rest.isEmpty) return null;
  final want = rest.toLowerCase();
  for (final s in ranked) {
    if (s.text.length > rest.length && s.text.toLowerCase().startsWith(want)) {
      return (completion: '$head${s.text}', suggestion: s);
    }
  }
  return null;
}

/// 제안으로 보일 꼴 — 앞의 날짜 말·끝의 문장부호를 떼고 띄어쓰기를 하나로.
/// 남는 말이 없거나 칩에 담기 긴 문장(여섯 어절·40자 넘음)이면 null.
String? normalizeSuggestionText(String input) {
  var t = input.trim().replaceAll(RegExp(r'\s+'), ' ');
  for (
    var m = leadingDatePhrase.firstMatch(t);
    m != null;
    m = leadingDatePhrase.firstMatch(t)
  ) {
    t = t.substring(m.end).trimLeft();
  }
  t = t.replaceFirst(RegExp(r'[\s.!~,]+$'), '');
  if (t.isEmpty || t.length > 40 || t.split(' ').length > 6) return null;
  return t;
}

/// 기록 한 줄이 그대로 다시 보내도 되는 입력이면 그 종류 — 입력바에서 저장까지 간
/// 호출 하나짜리 지출·할 일 완료·기분·반복 없는 일정. 즐겨찾기 제안도 같은 기준을 쓴다.
String? repeatableKindOf(Map<String, Object?> row) {
  final source = row['source'];
  if (source != 'backend' && source != 'on_device') return null;
  return _repeatableKind(row['functions_json']);
}

/// 호출 하나짜리이고 다시 보내도 되는 종류면 그 이름.
String? _repeatableKind(Object? functionsJson) {
  if (functionsJson is! String) return null;
  List<dynamic> calls;
  try {
    calls = jsonDecode(functionsJson) as List<dynamic>;
  } catch (_) {
    return null;
  }
  if (calls.length != 1 || calls.single is! Map) return null;
  final call = calls.single as Map;
  final args = call['arguments'] is Map ? call['arguments'] as Map : const {};
  switch (call['name']) {
    case 'add_expense':
      return 'expense';
    case 'complete_task':
      return 'task';
    case 'record_mood':
      return 'mood';
    case 'add_calendar':
      final repeat = args['repeat'];
      return repeat == null || repeat == 'none' ? 'event' : null;
  }
  return null;
}

/// 사용자가 숨긴 제안의 열쇠 — 기기에만 둔다(기기 기록 모두 지우기가 함께 지운다).
class InputSuggestionStore {
  const InputSuggestionStore();

  static const prefsKey = 'input_suggestions_hidden';

  /// 숨긴 열쇠는 이만큼만 둔다(오래된 것부터 버린다).
  static const maxHidden = 200;

  Future<Set<String>> hidden() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(prefsKey) ?? const []).toSet();
  }

  Future<void> hide(String key) async {
    final p = await SharedPreferences.getInstance();
    final list = [...?p.getStringList(prefsKey)]
      ..remove(key)
      ..add(key);
    final kept = list.length > maxHidden
        ? list.sublist(list.length - maxHidden)
        : list;
    await p.setStringList(prefsKey, kept);
  }
}

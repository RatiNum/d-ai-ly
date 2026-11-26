import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 사용자가 알려 준 것 하나 — '나는 평일 저녁 7시에 운동해', '치과는 오전 10시였어'.
@immutable
class UserNote {
  const UserNote({required this.text, required this.at, this.sentence});

  final String text;
  final DateTime at;

  /// 알려 줄 때 보고 있던 입력(근거 보기의 문장). 없을 수 있다.
  final String? sentence;

  Map<String, Object?> toJson() => {
    'text': text,
    'at': at.toIso8601String(),
    'sentence': ?sentence,
  };

  static UserNote? fromJson(Object? j) {
    if (j is! Map) return null;
    final text = (j['text'] as String?)?.trim() ?? '';
    if (text.isEmpty) return null;
    return UserNote(
      text: text,
      at: DateTime.tryParse(j['at'] as String? ?? '') ?? DateTime.now(),
      sentence: j['sentence'] as String?,
    );
  }
}

/// 사용자가 '근거 보기'에서 알려 준 습관·규칙을 기기에 모아 둔다(2026-11-26).
///
/// 입력마다 문장과 함께 서버로 보내, 문장에 없는 값(평소 시각·길이·분류 등)을 채울 때 참고하게
/// 한다 — 앱이 사용자에 맞춰 배우는 길이다. 서버는 저장하지 않는다. 최근 것이 앞이고
/// [maxNotes] 개까지(서버 상한과 같다), 한 줄은 [maxChars] 자까지.
class UserNotes {
  UserNotes._();

  static const _key = 'user_notes_v1';
  static const int maxNotes = 30;
  static const int maxChars = 200;

  /// 화면이 듣는 목록(최근 것이 앞). [load] 전에는 비어 있다.
  static final ValueNotifier<List<UserNote>> notes = ValueNotifier(const []);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      notes.value = [
        for (final j in list) ?UserNote.fromJson(j),
      ].take(maxNotes).toList();
    } catch (e) {
      debugPrint('user notes load failed: $e');
    }
  }

  /// 서버로 보낼 글들(최근 것이 앞).
  static Future<List<String>> texts() async {
    await load();
    return [for (final n in notes.value) n.text];
  }

  /// 하나 더한다. 같은 글이 있으면 맨 앞으로 옮긴다. 빈 글은 무시한다.
  static Future<void> add(String text, {String? sentence, DateTime? at}) async {
    await load();
    final t = text.trim();
    if (t.isEmpty) return;
    final clipped = t.length > maxChars ? t.substring(0, maxChars) : t;
    notes.value = [
      UserNote(text: clipped, at: at ?? DateTime.now(), sentence: sentence),
      ...notes.value.where((n) => n.text != clipped),
    ].take(maxNotes).toList();
    await _save();
  }

  static Future<void> remove(UserNote note) async {
    await load();
    notes.value = [
      for (final n in notes.value)
        if (!identical(n, note) && n.text != note.text) n,
    ];
    await _save();
  }

  static Future<void> _save() async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode([for (final n in notes.value) n.toJson()]),
      );
    } catch (e) {
      debugPrint('user notes save failed: $e');
    }
  }

  /// 테스트에서 비운다.
  @visibleForTesting
  static void debugReset() {
    _loaded = false;
    notes.value = const [];
  }
}

import 'dart:convert' show utf8;

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/korean_datetime.dart';

/// 복사한 문장 제안의 규칙 값.
abstract final class ClipboardRules {
  /// 이 길이(글자) 안의 문장만 — 너무 짧으면 뜻이 없고, 길면 기록 한 줄이 아니다.
  static const minLength = 4;
  static const maxLength = 200;
}

/// 붙여 넣을 꼴 — 앞뒤 공백을 떼고 줄바꿈·겹친 띄어쓰기를 하나로.
String normalizeClipText(String raw) =>
    raw.trim().replaceAll(RegExp(r'\s+'), ' ');

final _hangul = RegExp(r'[가-힣]');
final _linkLike = RegExp(r'://|www\.|\S+@\S+\.\S+', caseSensitive: false);

/// 기록처럼 보이는 문장인가 — 한글이 있고, 날짜·시각 표현이나 금액이 있다
/// ('내일 7시 강남역 저녁', '점심 9,000원', '커피 4500'). 링크·메일 주소는 아니다.
/// [text] 는 [normalizeClipText] 를 거친 꼴이다.
bool looksLikeRecord(String text) {
  if (text.length < ClipboardRules.minLength ||
      text.length > ClipboardRules.maxLength) {
    return false;
  }
  if (!_hangul.hasMatch(text) || _linkLike.hasMatch(text)) return false;
  return countKoreanDateExprs(text) > 0 ||
      extractKoreanTimeInfo(text) != null ||
      extractKoreanAmount(text) != null ||
      bareKoreanAmount(text) != null;
}

/// 문장의 지문(32비트 FNV-1a) — 같은 문장을 두 번 묻지 않으려고 이것만 남긴다. 문장은
/// 어디에도 저장하지 않는다.
String clipHash(String text) {
  var h = 0x811c9dc5;
  for (final b in utf8.encode(text)) {
    h ^= b;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// 설정 > 복사한 문장 제안(기본 on)과 마지막으로 물은 문장의 지문.
class ClipboardSuggestPrefs {
  const ClipboardSuggestPrefs();

  static const enabledKey = 'suggest.clipboard.enabled';
  static const offeredKey = 'suggest.clipboard.offered';

  Future<bool> enabled() async =>
      (await SharedPreferences.getInstance()).getBool(enabledKey) ?? true;

  Future<void> setEnabled(bool on) async =>
      (await SharedPreferences.getInstance()).setBool(enabledKey, on);

  Future<String?> lastOffered() async =>
      (await SharedPreferences.getInstance()).getString(offeredKey);

  Future<void> setLastOffered(String hash) async =>
      (await SharedPreferences.getInstance()).setString(offeredKey, hash);
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'usability_models.dart';

/// 사용성 측정 저장소 — 켜기·참가자 목록·끝난 시도를 SharedPreferences 에 둔다.
///
/// DB 테이블로 두지 않는 이유: 사용자 기록이 아니라 진행자의 측정값이라 백업·기기 기록
/// 지우기·DB 버전과 엮일 까닭이 없다. 하루 수십 건이라 JSON 한 덩이로 충분하다.
/// 기기 밖으로는 나가지 않는다(결과 화면에서 진행자가 내보낼 때만).
class UsabilityStore {
  const UsabilityStore();

  static const enabledKey = 'usability_mode';
  static const attemptsKey = 'usability_attempts';
  static const participantsKey = 'usability_participants';

  Future<bool> enabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(enabledKey) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(enabledKey, value);
  }

  Future<List<String>> participants() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(participantsKey) ?? const [];
  }

  Future<void> setParticipants(List<String> ids) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(participantsKey, ids);
  }

  Future<List<UsabilityAttempt>> attempts() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(attemptsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [for (final j in list) ?UsabilityAttempt.fromJson(j)];
    } on FormatException {
      return const [];
    }
  }

  Future<void> setAttempts(List<UsabilityAttempt> attempts) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      attemptsKey,
      jsonEncode([for (final a in attempts) a.toJson()]),
    );
  }

  /// 참가자와 시도 기록을 지운다(켜기는 남긴다 — 측정을 이어 갈 수 있게).
  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(attemptsKey);
    await p.remove(participantsKey);
  }
}

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';

/// 앱이 기기 안 기록에서 배운 것 한 줄 — "D-AI-LY가 배운 것" 화면에 그대로 보인다.
@immutable
class LearnedFact {
  const LearnedFact(this.text, {this.icon});

  /// 해요체 한 문장('점심은 보통 12시 반쯤 9,000원 안팎으로 써요').
  final String text;
  final IconData? icon;
}

/// 쓸수록 맞춰지는 기능 하나의 학습 — 무엇을 배웠는지 보여 주고, 끄고, 초기화한다.
///
/// 학습은 모두 기기 안 기록(지출·수입·일정·입력 기록)에서 계산하고 서버로 보내지 않는다.
/// 기록에서 계산하는 학습의 '초기화'는 기록을 지우지 않고 그 시각 이후 기록만 보게 한다
/// ([LearningPrefs.since]). 끄면 학습 전 기본 동작으로 돌아간다.
abstract class LearningSource {
  const LearningSource();

  /// 설정 키에 쓰는 고정 id('quick_order', 'amount_steps' 등).
  String get id;

  /// 묶음 제목('간편 입력 분류 순서').
  String title(AppLocalizations l);

  /// 이 학습이 무엇을 바꾸는지 한 문장.
  String description(AppLocalizations l);

  /// 지금까지 배운 것. 아직 없으면 빈 목록.
  Future<List<LearnedFact>> facts(AppLocalizations l);

  Future<bool> isEnabled() => LearningPrefs.enabled(id);

  Future<void> setEnabled(bool on) => LearningPrefs.setEnabled(id, on);

  /// 배운 것을 지운다. 기본은 '지금부터 다시 배우기'([LearningPrefs.markReset]).
  Future<void> reset() => LearningPrefs.markReset(id);
}

/// 학습 켜기·끄기와 초기화 시각 — SharedPreferences `learning.<id>.*`.
abstract final class LearningPrefs {
  static String _enabledKey(String id) => 'learning.$id.enabled';
  static String _sinceKey(String id) => 'learning.$id.since';

  /// 기본은 켜짐.
  static Future<bool> enabled(String id) async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey(id)) ?? true;

  static Future<void> setEnabled(String id, bool on) async =>
      (await SharedPreferences.getInstance()).setBool(_enabledKey(id), on);

  /// 초기화한 시각. 이 시각 이후 기록만 학습에 쓴다(초기화한 적 없으면 null).
  static Future<DateTime?> since(String id) async {
    final raw = (await SharedPreferences.getInstance()).getString(
      _sinceKey(id),
    );
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<void> markReset(String id, {DateTime? now}) async =>
      (await SharedPreferences.getInstance()).setString(
        _sinceKey(id),
        (now ?? DateTime.now()).toIso8601String(),
      );
}

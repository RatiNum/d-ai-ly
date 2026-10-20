import 'package:flutter/material.dart' show Icons;

import '../../../core/learning/learning_source.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../l10n/app_localizations.dart';
import '../../input/data/input_suggestions.dart';
import '../../insights/data/interaction_repository.dart';

/// 최근 입력 제안 — 입력바에서 저장까지 간 입력을 모아 칩·이어 쓰기로 다시 보여 준다.
///
/// 켜짐 값은 설정의 '최근 입력 제안'([AppPrefs.inputSuggestions]) 그 자체다(스위치가
/// 둘이 되지 않게). 초기화하면 그 시각 뒤의 입력부터 다시 모은다. 숨긴 제안은 사용자가
/// 고른 것이라 그대로 둔다.
class InputSuggestionsLearning extends LearningSource {
  InputSuggestionsLearning(
    this._interactions, {
    AppPrefs? prefs,
    this.store = const InputSuggestionStore(),
    DateTime Function() clock = DateTime.now,
  }) : _prefs = prefs ?? AppPrefs(),
       _clock = clock;

  static const sourceId = 'input_suggestions';

  /// 기기 기록 최근 이만큼만 본다.
  static const recentLimit = 300;

  /// 배운 것 화면에 보이는 입력 수.
  static const factLimit = 5;

  final InteractionRepository _interactions;
  final AppPrefs _prefs;
  final InputSuggestionStore store;
  final DateTime Function() _clock;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.setInputSuggestions;

  @override
  String description(AppLocalizations l) => l.learnInputSuggestionsDesc;

  @override
  Future<bool> isEnabled() => _prefs.inputSuggestions();

  @override
  Future<void> setEnabled(bool on) => _prefs.setInputSuggestions(on);

  /// 초기화 뒤의 기록(최근 것부터).
  Future<List<Map<String, Object?>>> _rows() async {
    final since = await LearningPrefs.since(id);
    final rows = await _interactions.recent(limit: recentLimit);
    if (since == null) return rows;
    return [
      for (final r in rows)
        if (DateTime.tryParse(r['occurred_at'] as String? ?? '') case final at?
            when !at.isBefore(since))
          r,
    ];
  }

  /// 칩에 띄울 순위(초기화 뒤 기록, 숨긴 것은 빼고). 켜짐은 부르는 쪽이 본다.
  Future<List<InputSuggestion>> ranked() async => _rank(await _rows());

  Future<List<InputSuggestion>> _rank(List<Map<String, Object?>> rows) async =>
      rankSuggestions(rows, now: _clock(), hidden: await store.hidden());

  /// "'커피 4500' · 6번 썼어요" — 순위가 높은 입력부터.
  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final rows = await _rows();
    final ranked = await _rank(rows);
    final counts = <String, int>{};
    for (final r in rows) {
      if (repeatableKindOf(r) == null) continue;
      final t = normalizeSuggestionText(r['input_text'] as String? ?? '');
      if (t == null) continue;
      final k = suggestionKey(t);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    return [
      for (final s in ranked.take(factLimit))
        LearnedFact(
          l.learnInputSuggestionsFact(s.text, counts[s.key] ?? 1),
          icon: Icons.history_rounded,
        ),
    ];
  }
}

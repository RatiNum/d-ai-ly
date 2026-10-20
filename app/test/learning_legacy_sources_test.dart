// 배운 것 화면에 함께 모은 예전 학습 둘 — 오전·오후 고친 것, 최근 입력 제안.
//
// 오전·오후: 끄면 제출에 배운 선호를 넘기지 않고, 초기화하면 그 전에 고친 것을 세지 않는다.
// 최근 입력: 켜짐 값이 곧 설정의 '최근 입력 제안'이고, 초기화하면 그 뒤 입력부터 다시
// 모은다(숨긴 제안은 남는다).
import 'dart:convert';

import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/core/settings/app_prefs.dart';
import 'package:daily_app/features/input/data/ampm_correction.dart';
import 'package:daily_app/features/input/data/input_suggestions.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/learning/sources/ampm_learning.dart';
import 'package:daily_app/features/learning/sources/input_suggestions_learning.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Log extends InteractionRepository {
  _Log(this.rows);

  /// 최근 것부터.
  final List<Map<String, Object?>> rows;

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      rows.take(limit).toList();

  @override
  Future<List<Map<String, Object?>>> bySource(
    String source, {
    int limit = 200,
  }) async => rows.where((r) => r['source'] == source).take(limit).toList();
}

Map<String, Object?> _flip(int hour, String to, DateTime at) => {
  'source': ampmCorrectionSource,
  'input_text': '$hour시 약속',
  'occurred_at': at.toUtc().toIso8601String(),
  'functions_json': jsonEncode([
    {
      'name': 'ampm_correction',
      'arguments': {'kind': 'calendar', 'hour': hour, 'to': to},
    },
  ]),
};

Map<String, Object?> _input(String text, DateTime at) => {
  'source': 'backend',
  'input_text': text,
  'occurred_at': at.toUtc().toIso8601String(),
  'functions_json': jsonEncode([
    {
      'name': 'add_expense',
      'arguments': {'amount': 4500},
    },
  ]),
};

Future<AppLocalizations> _ko() =>
    AppLocalizations.delegate.load(const Locale('ko'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('오전·오후 고친 것', () {
    final now = DateTime.now();
    late _Log log;

    setUp(() {
      log = _Log([
        _flip(8, 'pm', now.subtract(const Duration(days: 1))),
        _flip(8, 'pm', now.subtract(const Duration(days: 3))),
        _flip(9, 'am', now.subtract(const Duration(days: 10))),
      ]);
    });

    test('고친 기록에서 배운 것을 문장으로 보여 준다', () async {
      final l = await _ko();
      final facts = await AmpmLearning(log).facts(l);
      expect(facts.map((f) => f.text), ['8시는 저녁으로 봐요', '9시는 아침으로 봐요']);
    });

    test('끄면 제출에 넘기는 선호가 비고, 다시 켜면 돌아온다', () async {
      final container = ProviderContainer(
        overrides: [interactionRepositoryProvider.overrideWithValue(log)],
      );
      addTearDown(container.dispose);
      expect(await container.read(ampmPreferenceProvider.future), {
        8: 'pm',
        9: 'am',
      });

      await container.read(ampmLearningProvider).setEnabled(false);
      container.invalidate(ampmPreferenceProvider);
      expect(await container.read(ampmPreferenceProvider.future), isEmpty);
      // 배운 것 화면에는 그대로 보인다(고친 기록은 지우지 않는다).
      expect(
        await container.read(ampmLearningProvider).learned(),
        hasLength(2),
      );

      await container.read(ampmLearningProvider).setEnabled(true);
      container.invalidate(ampmPreferenceProvider);
      expect(await container.read(ampmPreferenceProvider.future), hasLength(2));
    });

    test('초기화하면 그 전에 고친 것은 세지 않는다', () async {
      final learning = AmpmLearning(log);
      await LearningPrefs.markReset(
        AmpmLearning.sourceId,
        now: now.subtract(const Duration(days: 2)),
      );
      expect(await learning.preference(), {8: 'pm'}, reason: '하루 전 것만');
      await learning.reset();
      expect(await learning.preference(), isEmpty);
      expect(await learning.facts(await _ko()), isEmpty);
    });

    test('시와 오전·오후에 맞는 때', () async {
      final l = await _ko();
      expect(ampmWhenLabel(l, 3, pm: false), '새벽으로');
      expect(ampmWhenLabel(l, 7, pm: false), '아침으로');
      expect(ampmWhenLabel(l, 11, pm: false), '오전으로');
      expect(ampmWhenLabel(l, 12, pm: false), '밤으로');
      expect(ampmWhenLabel(l, 12, pm: true), '낮으로');
      expect(ampmWhenLabel(l, 3, pm: true), '오후로');
      expect(ampmWhenLabel(l, 8, pm: true), '저녁으로');
      expect(ampmWhenLabel(l, 10, pm: true), '밤으로');
    });
  });

  group('최근 입력 제안', () {
    final now = DateTime.now();
    late _Log log;

    setUp(() {
      log = _Log([
        _input('커피 4500', now.subtract(const Duration(hours: 2))),
        _input('어제 커피 4500', now.subtract(const Duration(days: 1))),
        _input('점심 9000', now.subtract(const Duration(days: 2))),
        _input('커피 4500', now.subtract(const Duration(days: 5))),
      ]);
    });

    ProviderContainer container() {
      final c = ProviderContainer(
        overrides: [interactionRepositoryProvider.overrideWithValue(log)],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('켜짐 값이 곧 설정의 최근 입력 제안이다', () async {
      final c = container();
      final learning = c.read(inputSuggestionsLearningProvider);
      expect(await learning.isEnabled(), isTrue);

      await learning.setEnabled(false);
      expect(await AppPrefs().inputSuggestions(), isFalse, reason: '같은 설정');
      expect(
        await LearningPrefs.enabled(learning.id),
        isTrue,
        reason: '두 번째 스위치 없음',
      );
      c.invalidate(inputSuggestionsEnabledProvider);
      expect(await c.read(inputSuggestionsProvider.future), isEmpty);

      await AppPrefs().setInputSuggestions(true);
      expect(await learning.isEnabled(), isTrue);
      c.invalidate(inputSuggestionsEnabledProvider);
      expect(await c.read(inputSuggestionsProvider.future), isNotEmpty);
    });

    test('배운 것은 자주 쓴 입력과 횟수', () async {
      final facts = await container()
          .read(inputSuggestionsLearningProvider)
          .facts(await _ko());
      expect(facts.map((f) => f.text), [
        "'커피 4500' · 3번 썼어요",
        "'점심 9000' · 1번 썼어요",
      ]);
    });

    test('초기화하면 그 뒤 입력부터 다시 모으고, 숨긴 제안은 남는다', () async {
      final c = container();
      await const InputSuggestionStore().hide(suggestionKey('점심 9000'));
      await LearningPrefs.markReset(
        InputSuggestionsLearning.sourceId,
        now: now.subtract(const Duration(days: 3)),
      );
      final list = await c.read(inputSuggestionsProvider.future);
      expect(list.map((s) => s.text), ['커피 4500']);
      final facts = await c
          .read(inputSuggestionsLearningProvider)
          .facts(await _ko());
      expect(facts.map((f) => f.text), ["'커피 4500' · 2번 썼어요"]);

      await c.read(inputSuggestionsLearningProvider).reset();
      c.invalidate(inputSuggestionsProvider);
      expect(await c.read(inputSuggestionsProvider.future), isEmpty);
      expect(await const InputSuggestionStore().hidden(), {
        suggestionKey('점심 9000'),
      });
    });
  });
}

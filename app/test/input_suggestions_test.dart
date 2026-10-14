// 최근·자주 쓰는 입력 제안 — 기기 기록에서 다시 쓸 만한 문장을 고르고 세는 규칙.
//
// 같은 문장을 매일 치는 사용자('커피 4500', '헬스 완료')가 한 번의 탭으로 끝내게 한다.
// 고르는 기준이 틀리면 되묻기로 끝난 문장이나 여러 일이 섞인 문장이 칩이 되어, 누르는
// 순간 엉뚱한 것이 저장된다 — 그 경계를 고정한다.
import 'dart:convert';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/input/data/input_suggestions.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/settings/data/device_data_wiper.dart';
import 'package:daily_app/features/backup/backup_service.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _now = DateTime.utc(2026, 10, 14, 12);

Map<String, Object?> _row(
  String text,
  List<Map<String, dynamic>> calls, {
  int daysAgo = 0,
  String source = 'backend',
}) => {
  'input_text': text,
  'functions_json': jsonEncode(calls),
  'source': source,
  'occurred_at': _now.subtract(Duration(days: daysAgo)).toIso8601String(),
};

Map<String, dynamic> _expense(int amount) => {
  'name': 'add_expense',
  'arguments': {'amount': amount},
};

const _task = {
  'name': 'complete_task',
  'arguments': {'task_hint': '헬스'},
};

const _event = {
  'name': 'add_calendar',
  'arguments': {'title': '회의', 'time': '15:00'},
};

class _NoBackups extends BackupService {
  @override
  Future<int> deleteLocalBackups() async => 0;
}

void main() {
  group('제안으로 보일 꼴', () {
    test('앞의 날짜 말을 떼고 끝의 문장부호·겹친 띄어쓰기를 정리한다', () {
      expect(normalizeSuggestionText('어제 커피 4500'), '커피 4500');
      expect(normalizeSuggestionText('오늘은  점심 9000원!'), '점심 9000원');
      expect(normalizeSuggestionText('다음 주 금요일 7시 영화'), '7시 영화');
      expect(normalizeSuggestionText('10월 20일 치과'), '치과');
      expect(normalizeSuggestionText('10/20 치과'), '치과');
      expect(normalizeSuggestionText('어제 오늘'), isNull);
      // 문장 중간의 날짜 말은 그 문장의 일부다.
      expect(normalizeSuggestionText('택시 어제 15000'), '택시 어제 15000');
    });

    test('칩에 담기 긴 문장은 제안하지 않는다', () {
      expect(
        normalizeSuggestionText('오늘 점심에 회사 앞 김밥집에서 참치김밥이랑 라면 먹고 9000원 냈어'),
        isNull,
      );
    });
  });

  group('순위', () {
    test('같은 문장은 날짜 말·띄어쓰기가 달라도 하나로 모아 센다', () {
      final ranked = rankSuggestions([
        _row('커피 4500', [_expense(4500)]),
        _row('어제 커피 4500', [_expense(4500)], daysAgo: 1),
        _row('커피  4500', [_expense(4500)], daysAgo: 2),
        _row('점심 9000', [_expense(9000)]),
      ], now: _now);
      expect(ranked.map((s) => s.text), ['커피 4500', '점심 9000']);
      expect(ranked.first.score, greaterThan(2.5));
    });

    test('횟수에 최근성을 곱한다 — 두 달 전에 자주 친 것보다 이번 주의 것이 앞선다', () {
      final ranked = rankSuggestions([
        _row('헬스 완료', [_task], daysAgo: 1),
        _row('헬스 완료', [_task], daysAgo: 2),
        for (var i = 0; i < 4; i++)
          _row('택시 15000', [_expense(15000)], daysAgo: 60 + i),
      ], now: _now);
      expect(ranked.map((s) => s.text), ['헬스 완료', '택시 15000']);
    });

    test('입력바에서 저장까지 간 호출 하나짜리 문장만', () {
      final ranked = rankSuggestions([
        _row('커피 4500', [_expense(4500)]),
        _row('헬스 완료', [_task], source: 'on_device'),
        _row('3시 회의', [_event]),
        // 정정·일기 기록은 입력이 아니다.
        _row('8시 회의', [_event], source: 'ampm_correction'),
        _row('오늘 점심 김밥', [_expense(4000)], source: 'diary'),
        // 되묻기로 끝났거나 여러 일이 섞인 문장, 다시 하면 안 되는 일.
        _row('그거 미뤄줘', [
          {
            'name': 'request_clarification',
            'arguments': {
              'missing_fields': ['goal_hint'],
            },
          },
        ]),
        _row('커피 4500 쓰고 3시 회의', [_expense(4500), _event]),
        _row('토익 목표 만들어줘', [
          {
            'name': 'create_goal',
            'arguments': {'title': '토익'},
          },
        ]),
        _row('월급 300만원', [
          {
            'name': 'add_income',
            'arguments': {'amount': 3000000},
          },
        ]),
        _row('매주 월요일 9시 팀 회의', [
          {
            'name': 'add_calendar',
            'arguments': {'title': '팀 회의', 'repeat': 'weekly'},
          },
        ]),
        _row('깨진 기록', const []),
      ], now: _now);
      expect(ranked.map((s) => s.text).toSet(), {'커피 4500', '헬스 완료', '3시 회의'});
      expect(
        {for (final s in ranked) s.text: s.kind},
        {'커피 4500': 'expense', '헬스 완료': 'task', '3시 회의': 'event'},
      );
    });

    test('숨긴 제안은 빠진다', () {
      final ranked = rankSuggestions(
        [
          _row('커피 4500', [_expense(4500)]),
          _row('점심 9000', [_expense(9000)]),
        ],
        now: _now,
        hidden: {suggestionKey('커피4500')},
      );
      expect(ranked.map((s) => s.text), ['점심 9000']);
    });
  });

  test('지금 탭에 맞는 종류가 앞에, 다섯 개까지', () {
    final ranked = [
      for (final (t, k) in [
        ('헬스 완료', 'task'),
        ('3시 회의', 'event'),
        ('커피 4500', 'expense'),
        ('독서 완료', 'task'),
        ('점심 9000', 'expense'),
        ('택시 15000', 'expense'),
      ])
        InputSuggestion(text: t, kind: k, score: 1),
    ];
    expect(suggestionsForTab(ranked, 'expenses').map((s) => s.text), [
      '커피 4500',
      '점심 9000',
      '택시 15000',
      '헬스 완료',
      '3시 회의',
    ]);
    expect(suggestionsForTab(ranked, 'home').first.text, '헬스 완료');
    expect(suggestionsForTab(ranked, 'goals').take(2).map((s) => s.text), [
      '헬스 완료',
      '독서 완료',
    ]);
  });

  group('이어 쓰기', () {
    const ranked = [
      InputSuggestion(text: '커피 4500', kind: 'expense', score: 3),
      InputSuggestion(text: '커피 5200', kind: 'expense', score: 1),
      InputSuggestion(text: 'GS25 3000', kind: 'expense', score: 1),
    ];

    test('친 말로 시작하는 가장 높은 순위의 문장', () {
      expect(bestPrefixMatch(ranked, '커')?.completion, '커피 4500');
      expect(bestPrefixMatch(ranked, '커피 5')?.completion, '커피 5200');
      expect(bestPrefixMatch(ranked, 'gs')?.completion, 'GS25 3000');
      expect(bestPrefixMatch(ranked, '점'), isNull);
      // 다 친 문장에는 이을 말이 없다.
      expect(bestPrefixMatch(ranked, '커피 4500'), isNull);
    });

    test('앞에 친 날짜 말은 살린다', () {
      expect(bestPrefixMatch(ranked, '어제 커')?.completion, '어제 커피 4500');
      expect(bestPrefixMatch(ranked, '어제 '), isNull);
    });
  });

  group('기기 기록과 함께', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      await DatabaseHelper.resetForTest();
      SharedPreferences.setMockInitialValues({});
    });

    test('기록에서 계산하고, 숨기기·끄기·기기 기록 지우기를 따른다', () async {
      final repo = InteractionRepository();
      await repo.logInteraction(
        inputText: '어제 커피 4500',
        functions: [_expense(4500)],
        source: 'backend',
      );
      await repo.logInteraction(
        inputText: '헬스 완료',
        functions: [_task],
        source: 'on_device',
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);

      var list = await container.read(inputSuggestionsProvider.future);
      expect(list.map((s) => s.text).toSet(), {'커피 4500', '헬스 완료'});

      await const InputSuggestionStore().hide(suggestionKey('헬스 완료'));
      container.invalidate(inputSuggestionsProvider);
      list = await container.read(inputSuggestionsProvider.future);
      expect(list.map((s) => s.text), ['커피 4500']);

      SharedPreferences.setMockInitialValues({'input_suggestions': false});
      container.invalidate(inputSuggestionsEnabledProvider);
      expect(await container.read(inputSuggestionsProvider.future), isEmpty);

      SharedPreferences.setMockInitialValues({});
      await DeviceDataWiper(backups: _NoBackups()).wipeAll();
      container.invalidate(inputSuggestionsEnabledProvider);
      expect(await container.read(inputSuggestionsProvider.future), isEmpty);
    });

    test('숨긴 제안은 오래된 것부터 정해진 수만 남긴다', () async {
      const store = InputSuggestionStore();
      for (var i = 0; i < InputSuggestionStore.maxHidden + 3; i++) {
        await store.hide('k$i');
      }
      await store.hide('k5'); // 다시 숨기면 가장 최근으로
      final hidden = await store.hidden();
      expect(hidden, hasLength(InputSuggestionStore.maxHidden));
      expect(hidden.contains('k0'), isFalse);
      expect(hidden.contains('k5'), isTrue);
    });
  });
}

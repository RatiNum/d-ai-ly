// 즐겨찾기 제안 — 같은 입력을 30일 안에 세 번 저장하면 한 번 묻고, 둔 것은 칩 줄 맨 앞.
//
// 세는 기준은 최근 입력 제안과 같다(입력바에서 저장까지 간 호출 하나짜리 입력, 앞의 날짜
// 말을 뗀 꼴). 간편 입력은 종류·분류·메모·금액이 같아야 같은 것이다. 한 번 물은 것은
// 답과 상관없이 다시 묻지 않는다.
import 'dart:convert';

import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/expenses/data/quick_money_saver.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/suggestions/data/favorites.dart';
import 'package:daily_app/features/suggestions/data/suggestion_prefs.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/features/suggestions/favorite_offers.dart';
import 'package:daily_app/features/suggestions/suggestion_providers.dart';
import 'package:daily_app/l10n/app_localizations_ko.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2026, 10, 20, 3);

Map<String, Object?> _row(
  String text, {
  int daysAgo = 0,
  String source = 'backend',
  int calls = 1,
}) => {
  'input_text': text,
  'functions_json': jsonEncode([
    for (var i = 0; i < calls; i++)
      {
        'name': 'add_expense',
        'arguments': {'amount': 4500},
      },
  ]),
  'source': source,
  'occurred_at': _now.subtract(Duration(days: daysAgo)).toIso8601String(),
};

const _cafe = Favorite.quick(
  money: QuickMoneyKind.expense,
  categoryId: 'cafe',
  memo: '스타벅스',
  amount: 4500,
);

class _Log extends InteractionRepository {
  _Log(this.rows);

  final List<Map<String, Object?>> rows;

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      rows.take(limit).toList();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('문장 즐겨찾기 후보', () {
    test('30일 안에 세 번째면 후보 — 앞의 날짜 말을 뗀 꼴로 센다', () {
      final rows = [
        _row('커피 4500'),
        _row('어제 커피  4500', daysAgo: 1),
        _row('커피4500', daysAgo: 20),
      ];
      final f = textFavoriteCandidate(rows, '커피 4500', now: _now);
      expect(f, const Favorite.text('커피 4500'));
    });

    test('두 번뿐, 30일 넘은 기록, 여러 일이 섞인 문장·정정 기록은 세지 않는다', () {
      expect(
        textFavoriteCandidate(
          [_row('커피 4500'), _row('커피 4500', daysAgo: 1)],
          '커피 4500',
          now: _now,
        ),
        isNull,
      );
      expect(
        textFavoriteCandidate(
          [
            _row('커피 4500'),
            _row('커피 4500', daysAgo: 1),
            _row('커피 4500', daysAgo: 31),
          ],
          '커피 4500',
          now: _now,
        ),
        isNull,
      );
      expect(
        textFavoriteCandidate(
          [
            _row('커피 4500'),
            _row('커피 4500', daysAgo: 1, calls: 2),
            _row('커피 4500', daysAgo: 2, source: 'ampm_correction'),
          ],
          '커피 4500',
          now: _now,
        ),
        isNull,
      );
    });

    test('이미 즐겨찾기이거나 물었던 것, 초기화 전 기록은 세지 않는다', () {
      final rows = [
        _row('커피 4500'),
        _row('커피 4500', daysAgo: 1),
        _row('커피 4500', daysAgo: 2),
      ];
      expect(
        textFavoriteCandidate(
          rows,
          '커피 4500',
          now: _now,
          skip: {const Favorite.text('커피  4500').key},
        ),
        isNull,
      );
      expect(
        textFavoriteCandidate(
          rows,
          '커피 4500',
          now: _now,
          since: _now.subtract(const Duration(days: 1, hours: 1)),
        ),
        isNull,
      );
    });
  });

  test('간편 입력 후보 — 종류·분류·메모·금액이 모두 같아야 같은 것', () {
    final log = [
      (_cafe, _now),
      (_cafe, _now.subtract(const Duration(days: 3))),
      (
        const Favorite.quick(
          money: QuickMoneyKind.expense,
          categoryId: 'cafe',
          memo: '스타벅스',
          amount: 5000,
        ),
        _now,
      ),
      (
        const Favorite.quick(
          money: QuickMoneyKind.expense,
          categoryId: 'cafe',
          amount: 4500,
        ),
        _now,
      ),
    ];
    expect(quickFavoriteCandidate(log, _cafe, now: _now), isNull);
    final third = [...log, (_cafe, _now.subtract(const Duration(days: 29)))];
    expect(quickFavoriteCandidate(third, _cafe, now: _now), _cafe);
    expect(
      quickFavoriteCandidate(third, _cafe, now: _now, skip: {_cafe.key}),
      isNull,
    );
  });

  test('을/를 — 받침과 숫자를 읽는 소리로', () {
    expect(josaEulReul('커피 4500'), '을');
    expect(josaEulReul('스타벅스 4,500원'), '을');
    expect(josaEulReul('헬스 완료'), '를');
    expect(josaEulReul('점심 9002'), '를');
    expect(josaEulReul('택시 7'), '을');
  });

  test('즐겨찾기 이름 — 간편 입력은 메모, 없으면 분류', () {
    final l = AppLocalizationsKo();
    expect(favoriteLabel(l, _cafe), '스타벅스 4,500원');
    expect(
      favoriteLabel(
        l,
        const Favorite.quick(
          money: QuickMoneyKind.income,
          categoryId: 'allowance',
          amount: 50000,
        ),
      ),
      '용돈 50,000원',
    );
    expect(favoriteLabel(l, const Favorite.text('헬스 완료')), '헬스 완료');
  });

  group('기기 저장', () {
    test('둔 순서대로 남고, 빼도 다시 묻지 않으며, 열두 개를 넘으면 오래된 것부터 뺀다', () async {
      const store = FavoritesStore();
      await store.add(const Favorite.text('커피 4500'));
      await store.add(_cafe);
      await store.add(const Favorite.text('커피  4500'));
      expect(await store.favorites(), [const Favorite.text('커피 4500'), _cafe]);
      expect((await store.favorites()).last.memo, '스타벅스', reason: 'JSON 왕복');

      await store.remove(_cafe.key);
      expect(await store.favorites(), [const Favorite.text('커피 4500')]);
      expect(await store.skipKeys(), contains(_cafe.key));

      for (var i = 0; i < 12; i++) {
        await store.add(Favorite.text('물 $i'));
      }
      final list = await store.favorites();
      expect(list, hasLength(FavoriteRules.maxFavorites));
      expect(list.first, const Favorite.text('물 0'));
    });

    test('간편 입력 기록은 30일이 지나면 버린다', () async {
      const store = FavoritesStore();
      await store.logQuick(_cafe, _now.subtract(const Duration(days: 40)));
      await store.logQuick(_cafe, _now);
      final log = await store.quickLog();
      expect(log, hasLength(1));
      expect(log.single.$2, _now);
    });

    test('기기 기록 모두 지우기는 즐겨찾기·제안 기록을 지운다', () async {
      const store = FavoritesStore();
      await store.add(_cafe);
      await store.logQuick(_cafe, _now);
      await const TimePatternStore().dismiss('k', DateTime(2026, 10, 20));
      final prefs = await SharedPreferences.getInstance();
      await wipeSuggestionRecords(prefs);
      expect(await store.favorites(), isEmpty);
      expect(await store.quickLog(), isEmpty);
      expect(await store.offered(), isEmpty);
      expect(await const TimePatternStore().dismissals(), isEmpty);
    });
  });

  group('학습(LearningSource favorites)', () {
    test('배운 것은 둔 즐겨찾기를 해요체로', () async {
      const s = FavoritesLearning();
      await s.store.add(const Favorite.text('커피 4500'));
      await s.store.add(_cafe);
      final facts = await s.facts(AppLocalizationsKo());
      expect(facts.map((f) => f.text), [
        "'커피 4500'을 즐겨찾기로 뒀어요",
        "'스타벅스 4,500원'을 즐겨찾기로 뒀어요",
      ]);
    });

    test('초기화는 물어본 것·간편 입력 기록만 지우고 즐겨찾기는 남긴다', () async {
      var changed = 0;
      final s = FavoritesLearning(onChanged: () => changed++);
      await s.store.add(_cafe);
      await s.store.markOffered('t:커피4500');
      await s.store.logQuick(_cafe, DateTime.now());
      await s.reset();
      expect(await s.store.favorites(), [_cafe]);
      expect(await s.store.offered(), isEmpty);
      expect(await s.store.skipKeys(), {_cafe.key}, reason: '둔 것은 묻지 않는다');
      expect(await s.store.quickLog(), isEmpty);
      expect(await LearningPrefs.since(FavoritesLearning.sourceId), isNotNull);
      expect(changed, 1);
    });
  });

  group('묻기(컨테이너)', () {
    ProviderContainer containerWith(List<Map<String, Object?>> rows) {
      final c = ProviderContainer(
        overrides: [
          interactionRepositoryProvider.overrideWithValue(_Log(rows)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('입력바 세 번째 저장이면 묻고, 한 번 물은 것은 다시 묻지 않는다', () async {
      final now = DateTime.now().toUtc();
      final rows = [
        for (var i = 0; i < 3; i++)
          {
            ..._row('커피 4500'),
            'occurred_at': now.subtract(Duration(days: i)).toIso8601String(),
          },
      ];
      final c = containerWith(rows);
      await offerTextFavorite(c, '커피 4500');
      expect(c.read(favoriteOfferProvider), const Favorite.text('커피 4500'));

      c.read(favoriteOfferProvider.notifier).clear();
      await offerTextFavorite(c, '커피 4500');
      expect(c.read(favoriteOfferProvider), isNull, reason: '이미 물었다');
    });

    test('학습을 끄면 묻지도, 간편 입력을 남기지도 않는다', () async {
      final c = containerWith([
        for (var i = 0; i < 3; i++) _row('커피 4500', daysAgo: i),
      ]);
      await c.read(favoritesLearningProvider).setEnabled(false);
      await offerTextFavorite(c, '커피 4500');
      expect(c.read(favoriteOfferProvider), isNull);
      expect(await c.read(favoritesProvider.future), isEmpty);
    });

    test('간편 입력을 같은 내용으로 세 번 저장하면 시트가 닫힌 뒤 묻는다', () async {
      final c = containerWith(const []);
      final saved = QuickSaved(
        kind: QuickMoneyKind.expense,
        id: 1,
        category: quickCategoryById(QuickMoneyKind.expense, 'cafe')!,
        amount: 4500,
        date: '2026-10-20',
      );
      Future<void> save() async {
        quickEntrySaved(c, saved, memo: ' 스타벅스 ');
        // 고리는 기다리지 않고 돈다 — 기록이 끝나기를 기다린다.
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      await save();
      await save();
      expect(c.read(favoriteOfferProvider), isNull);
      await save();
      expect(c.read(favoriteOfferProvider), _cafe);
    });
  });
}

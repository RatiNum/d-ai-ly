import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings/app_prefs.dart';
import '../core/utils/category.dart';
import '../core/utils/date_keys.dart';
import '../features/expenses/data/expenses_repository.dart';
import '../features/expenses/data/quick_amount_steps.dart';
import '../features/expenses/data/quick_learning.dart';
import '../features/expenses/data/quick_memo_suggest.dart';
import '../features/expenses/data/quick_money_catalog.dart';
import '../features/expenses/data/quick_order.dart';
import 'clock_provider.dart';
import 'expenses_provider.dart';
import 'settings_provider.dart';

/// 간편 입력에 보이는 분류 — 바꾸면 바로 저장하고, 열려 있는 간편 입력에도 바로 보인다.
///
/// 분류는 하나 이상 남는다(마지막 하나는 뺄 수 없다).
class QuickCategoriesController extends StateNotifier<List<QuickCategory>> {
  QuickCategoriesController(this._prefs, this.kind)
    : super(resolveVisible(kind, null)) {
    _load();
  }

  final AppPrefs _prefs;
  final QuickMoneyKind kind;

  /// 저장값을 읽기 전에 사용자가 고쳤으면 늦게 온 저장값으로 덮지 않는다.
  bool _touched = false;

  Future<void> _load() async {
    try {
      final saved = await _prefs.quickCategories(kind.name);
      if (!mounted || _touched || saved == null) return;
      state = resolveVisible(kind, saved);
    } catch (_) {
      // 설정을 못 읽으면 기본 목록.
    }
  }

  bool contains(String id) => state.any((c) => c.id == id);

  /// 끝에 더한다(이미 있으면 그대로).
  void add(String id) {
    final c = quickCategoryById(kind, id);
    if (c == null || contains(id)) return;
    _set([...state, c]);
  }

  /// 뺀다. 마지막 하나는 빼지 않고 false.
  bool remove(String id) {
    if (!contains(id)) return true;
    if (state.length <= 1) return false;
    _set([
      for (final c in state)
        if (c.id != id) c,
    ]);
    return true;
  }

  /// 있으면 빼고 없으면 더한다. 마지막 하나를 빼려 했으면 false.
  bool toggle(String id) {
    if (contains(id)) return remove(id);
    add(id);
    return true;
  }

  /// [from] 자리의 분류를 옮겨 [to] 자리에 둔다([to] 는 옮긴 뒤의 자리 —
  /// SliverReorderableList.onReorderItem 과 같은 규칙).
  void move(int from, int to) {
    if (from < 0 || from >= state.length) return;
    final target = to.clamp(0, state.length - 1);
    if (target == from) return;
    final next = [...state];
    final c = next.removeAt(from);
    next.insert(target, c);
    _set(next);
  }

  /// 기본 목록으로 되돌린다.
  Future<void> reset() async {
    _touched = true;
    state = resolveVisible(kind, null);
    try {
      await _prefs.clearQuickCategories(kind.name);
    } catch (_) {}
  }

  void _set(List<QuickCategory> next) {
    _touched = true;
    state = next;
    _save(next);
  }

  Future<void> _save(List<QuickCategory> list) async {
    try {
      await _prefs.setQuickCategories(kind.name, [for (final c in list) c.id]);
    } catch (_) {}
  }
}

final quickCategoriesProvider =
    StateNotifierProvider.family<
      QuickCategoriesController,
      List<QuickCategory>,
      QuickMoneyKind
    >(
      (ref, kind) =>
          QuickCategoriesController(ref.watch(appPrefsProvider), kind),
    );

/// 자주 쓴 금액을 세는 기간.
const quickFrequentDays = 120;

/// 이 분류로 최근 [quickFrequentDays]일 동안 자주 저장한 금액(최대 3개). [name] 이 null
/// 이면 미분류. 월급은 옛 이름(급여·봉급)으로 저장된 수입도 함께 센다.
final quickFrequentAmountsProvider = FutureProvider.autoDispose
    .family<List<int>, ({QuickMoneyKind kind, String? name})>((ref, key) async {
      final today = ref.watch(currentDayProvider);
      final since = ymd(
        DateTime(today.year, today.month, today.day - quickFrequentDays),
      );
      final income = key.kind == QuickMoneyKind.income;
      final name = key.name;
      return ref
          .watch(expensesRepositoryProvider)
          .frequentAmounts(
            income: income,
            categories: name == null
                ? const []
                : income
                ? incomeCategoryNames(name)
                : [name],
            since: since,
          );
    });

// ── 쓸수록 맞춰지는 간편 입력 ────────────────────────────────

/// 간편 입력 학습이 보는 '지금' — 테스트가 시각을 고정한다.
final quickLearningClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 분류 자동 정렬(`quick_order`).
final quickOrderLearningProvider = Provider<QuickOrderLearning>(
  (ref) => QuickOrderLearning(
    ref.watch(expensesRepositoryProvider),
    ref.watch(appPrefsProvider),
    clock: ref.watch(quickLearningClockProvider),
  ),
);

/// 금액 버튼 학습(`amount_steps`).
final amountStepsLearningProvider = Provider<AmountStepsLearning>(
  (ref) => AmountStepsLearning(
    ref.watch(expensesRepositoryProvider),
    clock: ref.watch(quickLearningClockProvider),
  ),
);

/// 메모 자동 완성(`memo_suggest`).
final memoSuggestLearningProvider = Provider<MemoSuggestLearning>(
  (ref) => MemoSuggestLearning(
    ref.watch(expensesRepositoryProvider),
    clock: ref.watch(quickLearningClockProvider),
  ),
);

/// 간편 입력 시트가 열릴 때 한 번 계산하는 학습 결과(종류 하나). 학습을 끄면 그 칸은
/// 비어 있고 시트는 학습 전처럼 동작한다.
@immutable
class QuickLearned {
  const QuickLearned({
    this.order = const {},
    this.steps = const {},
    this.memos = const {},
  });

  /// 첫 줄 정렬 점수(분류 id → 점수) — [orderFirstRow] 에 넘긴다.
  final Map<String, double> order;

  /// 배운 금액 버튼(분류 id → 버튼 네 개). 없는 분류는 목록의 기본 버튼.
  final Map<String, List<int>> steps;

  /// 분류마다 써 본 메모(분류 id → 메모 모음) — 메모 칸 아래 칩.
  final Map<String, MemoBook> memos;
}

/// 시트가 열릴 때 지출·수입 행을 한 번 읽어 학습마다 나눠 계산한다.
class QuickLearnedLoader {
  const QuickLearnedLoader(
    this._repo, {
    required QuickOrderLearning order,
    required AmountStepsLearning steps,
    required MemoSuggestLearning memos,
  }) : _order = order,
       _steps = steps,
       _memos = memos;

  final ExpensesRepository _repo;
  final QuickOrderLearning _order;
  final AmountStepsLearning _steps;
  final MemoSuggestLearning _memos;

  Future<QuickLearned> load(
    QuickMoneyKind kind, {
    required DateTime now,
  }) async {
    final records = await loadQuickRecords(_repo, kind, now: now);
    return QuickLearned(
      order: await _order.scores(records, now),
      steps: await _steps.steps(records),
      memos: await _memos.books(records),
    );
  }
}

final quickLearnedLoaderProvider = Provider<QuickLearnedLoader>(
  (ref) => QuickLearnedLoader(
    ref.watch(expensesRepositoryProvider),
    order: ref.watch(quickOrderLearningProvider),
    steps: ref.watch(amountStepsLearningProvider),
    memos: ref.watch(memoSuggestLearningProvider),
  ),
);

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../calendar/widgets/event_actions.dart';
import '../../calendar/widgets/event_form.dart';
import '../../expenses/widgets/expense_form.dart';
import '../../expenses/widgets/income_form.dart';
import '../../expenses/widgets/money_actions.dart';
import '../../goals/widgets/goal_detail_sheet.dart';
import '../data/recent_searches.dart';
import '../data/search_repository.dart';
import 'search_format.dart';

/// 통합 검색 — 종류 칩으로 거르고, 결과를 누르면 그 기록의 수정·상세 시트가 열린다.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.repository, this.recents});

  /// 테스트용 주입(없으면 기기 DB·저장소).
  final SearchRepository? repository;
  final RecentSearchStore? recents;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _fieldFocus = FocusNode();
  late final SearchRepository _repo = widget.repository ?? SearchRepository();
  late final RecentSearchStore _recents =
      widget.recents ?? const RecentSearchStore();

  SearchResults _results = SearchResults.empty;

  /// [_results] 를 찾은 검색어(입력 중이면 지금 칸의 글과 다를 수 있다).
  String _resultQuery = '';
  int _seq = 0;

  /// 고른 종류(null 이면 전체).
  SearchKind? _filter;

  List<String> _recent = const [];

  /// 결과를 여는 중(두 번 눌러 시트가 둘 뜨지 않게).
  bool _opening = false;

  // 연 기록의 '되돌리기'(스낵바)는 이 화면을 거치지 않고 프로바이더만 무효화한다 — 그
  // 프로바이더를 지켜보다가 다시 찾아 목록을 맞춘다.
  final _expenseMonths = <String>{};
  final _incomeMonths = <String>{};
  bool _watchEvents = false;

  @override
  void initState() {
    super.initState();
    _recents.load().then((r) {
      if (mounted) setState(() => _recent = r);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _fieldFocus.dispose();
    super.dispose();
  }

  String get _query => _controller.text.trim();

  List<SearchHit> get _visible => _filter == null
      ? _results.hits
      : _results.hits.where((h) => h.kind == _filter).toList();

  void _onChanged(String text) {
    setState(() {}); // 지우기 단추
    _search(text);
  }

  Future<void> _search(String text) async {
    final seq = ++_seq;
    final results = await _repo.search(text);
    if (!mounted || seq != _seq) return;
    setState(() {
      _results = results;
      _resultQuery = text.trim();
    });
  }

  /// 연 기록을 고치거나 지운 뒤 — 같은 검색어로 다시 찾는다(고른 위치는 둔다).
  Future<void> _refresh() => _search(_controller.text);

  void _clear() {
    _controller.clear();
    _seq++;
    setState(() {
      _results = SearchResults.empty;
      _resultQuery = '';
    });
    _fieldFocus.requestFocus();
  }

  Future<void> _remember(String text) async {
    if (text.trim().isEmpty) return;
    final next = await _recents.add(text);
    if (mounted) setState(() => _recent = next);
  }

  void _useRecent(String q) {
    _controller.value = TextEditingValue(
      text: q,
      selection: TextSelection.collapsed(offset: q.length),
    );
    _onChanged(q);
    _remember(q);
    _fieldFocus.requestFocus();
  }

  Future<void> _removeRecent(String q) async {
    final next = await _recents.remove(q);
    if (mounted) setState(() => _recent = next);
  }

  Future<void> _clearRecent() async {
    await _recents.clear();
    if (mounted) setState(() => _recent = const []);
  }

  /// 결과를 연다 — 그 행을 지금 다시 읽어(검색한 뒤 바뀌었을 수 있다) 수정·상세 시트로.
  Future<void> _open(SearchHit hit) async {
    if (_opening) return;
    _opening = true;
    try {
      await _openRow(hit);
    } finally {
      _opening = false;
    }
  }

  Future<void> _openRow(SearchHit hit) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    unawaited(_remember(_controller.text));

    final row = await _repo.loadRow(hit.kind, hit.id);
    final goalId = row?['goal_id'];
    final goal = hit.kind == SearchKind.task && goalId is int
        ? await _repo.loadRow(SearchKind.goal, goalId)
        : null;
    if (!mounted) return;
    if (row == null || (hit.kind == SearchKind.task && goal == null)) {
      showAppSnack(messenger, l.searchItemGone, replace: true);
      await _refresh();
      return;
    }

    switch (hit.kind) {
      case SearchKind.expense:
      case SearchKind.income:
        await _openMoney(row, income: hit.kind == SearchKind.income);
      case SearchKind.event:
        setState(() => _watchEvents = true);
        final result = await EventFormSheet.show(context, event: row);
        if (result == EventFormResult.delete && mounted) {
          await deleteEventWithUndo(context, ref, row);
        }
      case SearchKind.goal:
        await GoalDetailSheet.show(context, row);
      case SearchKind.task:
        await GoalDetailSheet.show(context, goal!);
    }
    if (mounted) await _refresh();
  }

  Future<void> _openMoney(
    Map<String, dynamic> row, {
    required bool income,
  }) async {
    final date = row['date'] as String? ?? '';
    final month = date.length >= 7 ? date.substring(0, 7) : null;
    if (month == null) return;
    setState(() => (income ? _incomeMonths : _expenseMonths).add(month));
    final result = income
        ? await IncomeFormSheet.show(context, month, income: row)
        : await ExpenseFormSheet.show(context, month, expense: row);
    if (result == MoneyFormResult.delete && mounted) {
      await deleteMoneyWithUndo(
        context,
        ref,
        row,
        isIncome: income,
        month: month,
      );
    }
  }

  void _onDataChanged(AsyncValue<Object?> next) {
    if (!next.isLoading && _query.isNotEmpty) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    for (final m in _expenseMonths) {
      ref.listen(expensesProvider(m), (_, next) => _onDataChanged(next));
    }
    for (final m in _incomeMonths) {
      ref.listen(incomesProvider(m), (_, next) => _onDataChanged(next));
    }
    if (_watchEvents) {
      ref.listen(calendarEventsProvider, (_, next) => _onDataChanged(next));
    }

    final l = AppLocalizations.of(context)!;
    final query = _query;
    final hasResults = query.isNotEmpty && _results.hits.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          focusNode: _fieldFocus,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l.searchHint,
            border: InputBorder.none,
          ),
          onChanged: _onChanged,
          // 자판의 검색 단추는 검색어를 최근 검색에 남긴다(결과는 치는 대로 이미 떠 있다).
          onSubmitted: _remember,
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: l.searchClear,
              onPressed: _clear,
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _KindChips(
            selected: _filter,
            results: hasResults ? _results : null,
            onSelected: (k) => setState(() => _filter = k),
          ),
          Expanded(child: _body(context, l, query)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l, String query) {
    if (query.isEmpty) {
      if (_recent.isEmpty) {
        return EmptyState(
          icon: Icons.search,
          title: l.searchTitle,
          subtitle: l.searchEmptySub,
        );
      }
      return _RecentList(
        recent: _recent,
        onTap: _useRecent,
        onRemove: _removeRecent,
        onClearAll: _clearRecent,
      );
    }
    final visible = _visible;
    if (visible.isEmpty) {
      // 입력 중 첫 결과가 오기 전에는 '없어요'를 번쩍 띄우지 않는다.
      if (_resultQuery != query) return const SizedBox.shrink();
      return EmptyState(
        icon: Icons.search_off,
        title: l.searchNoResultTitle,
        subtitle: l.searchNoResultSub,
      );
    }
    final today = ref.watch(currentDayProvider);
    final locale = Localizations.localeOf(context).toString();
    // 전체 보기는 종류마다 머리를 단다(목록은 이미 종류 순서다).
    final entries = <Object>[];
    for (var i = 0; i < visible.length; i++) {
      final kind = visible[i].kind;
      if (_filter == null && (i == 0 || visible[i - 1].kind != kind)) {
        entries.add(kind);
      }
      entries.add(i);
    }
    return ListView.builder(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemCount: entries.length,
      itemBuilder: (context, n) {
        final e = entries[n];
        if (e is SearchKind) {
          return _GroupHeader(
            label: l.searchCount(
              searchKindLabel(l, e),
              _countText(_results, e),
            ),
          );
        }
        final i = e as int;
        return _ResultTile(
          hit: visible[i],
          query: _resultQuery,
          today: today,
          locale: locale,
          onTap: () => _open(visible[i]),
        );
      },
    );
  }
}

/// 칩·머리의 건수 — 잘렸으면 '50+'.
String _countText(SearchResults r, SearchKind? kind) {
  if (kind == null) {
    final more = r.truncated.isNotEmpty;
    return '${r.hits.length}${more ? '+' : ''}';
  }
  return r.truncated.contains(kind)
      ? '${SearchRepository.perKind}+'
      : '${r.count(kind)}';
}

/// 종류 칩: 전체 · 일정 · 지출 · 수입 · 목표 · 할 일(결과가 있으면 건수까지).
class _KindChips extends StatelessWidget {
  const _KindChips({
    required this.selected,
    required this.results,
    required this.onSelected,
  });

  final SearchKind? selected;
  final SearchResults? results;
  final ValueChanged<SearchKind?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final r = results;
    String label(SearchKind? kind) {
      final name = kind == null ? l.searchFilterAll : searchKindLabel(l, kind);
      return r == null ? name : l.searchCount(name, _countText(r, kind));
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          for (final kind in <SearchKind?>[null, ...SearchKind.values])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                showCheckmark: false,
                selected: selected == kind,
                onSelected: (_) => onSelected(kind),
                label: Text(label(kind)),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// 결과 한 줄 — 찾은 말을 굵게 칠한 이름, 금액·날짜·분류(또는 상태) 부제.
class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.hit,
    required this.query,
    required this.today,
    required this.locale,
    required this.onTap,
  });

  final SearchHit hit;
  final String query;
  final DateTime today;
  final String locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final money = MoneyColors.of(context);
    final h = hit;
    final mark = TextStyle(fontWeight: FontWeight.w800, color: scheme.primary);
    final parts = searchHitParts(l, h, today: today, locale: locale);
    final sub = <TextSpan>[];
    for (final p in parts) {
      if (sub.isNotEmpty) sub.add(const TextSpan(text: ' · '));
      switch (p.role) {
        case SearchPartRole.expenseAmount:
        case SearchPartRole.incomeAmount:
          sub.add(
            TextSpan(
              text: p.text,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: p.role == SearchPartRole.incomeAmount
                    ? money.incomeFg
                    : money.expenseFg,
              ),
            ),
          );
        case SearchPartRole.category:
          sub.addAll(highlightMatches(p.text, query, highlight: mark));
        case SearchPartRole.plain:
          sub.add(TextSpan(text: p.text));
      }
    }
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Icon(
          _kindIcon(h),
          size: 20,
          color: scheme.onSurfaceVariant,
          semanticLabel: searchKindLabel(l, h.kind),
        ),
      ),
      title: Text.rich(
        TextSpan(
          children: _keepAllSpans(
            highlightMatches(
              searchHitTitle(l, h),
              h.title.isEmpty ? '' : query,
              highlight: mark,
            ),
          ),
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: sub.isEmpty
          ? null
          : Text.rich(
              TextSpan(children: _keepAllSpans(sub)),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
      onTap: onTap,
    );
  }
}

/// 조각마다 어절 단위 줄바꿈([keepAll])을 걸고, 강조 조각과 그 옆 글자 사이(띄어쓰기가
/// 아닌 곳)에서도 줄이 갈리지 않게 결합자를 잇는다 — 글자 2배·좁은 폭에서 '2025/년'처럼
/// 어절 가운데가 잘렸다.
List<TextSpan> _keepAllSpans(List<TextSpan> spans) {
  final out = <TextSpan>[];
  String? prev;
  for (final s in spans) {
    final text = s.text ?? '';
    if (text.isEmpty) continue;
    final joined = prev != null && !_isSpace(prev) && !_isSpace(text[0]);
    out.add(
      TextSpan(
        text: '${joined ? '\u2060' : ''}${keepAll(text)}',
        style: s.style,
      ),
    );
    prev = text[text.length - 1];
  }
  return out;
}

bool _isSpace(String ch) => ch.trim().isEmpty;

IconData _kindIcon(SearchHit h) => switch (h.kind) {
  SearchKind.event => Icons.event_outlined,
  SearchKind.expense => Icons.receipt_long_outlined,
  SearchKind.income => Icons.payments_outlined,
  SearchKind.goal => Icons.flag_outlined,
  SearchKind.task => h.done ? Icons.check_circle : Icons.radio_button_unchecked,
};

/// 검색어가 비었을 때 — 최근 검색 다섯 개(누르면 다시 찾고, ×로 하나씩 지운다).
class _RecentList extends StatelessWidget {
  const _RecentList({
    required this.recent,
    required this.onTap,
    required this.onRemove,
    required this.onClearAll,
  });

  final List<String> recent;
  final ValueChanged<String> onTap;
  final ValueChanged<String> onRemove;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    keepAll(l.searchRecentTitle),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: onClearAll,
                child: Text(l.searchRecentClearAll),
              ),
            ],
          ),
        ),
        for (final q in recent)
          ListTile(
            leading: Icon(Icons.history, color: scheme.onSurfaceVariant),
            title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => onTap(q),
            trailing: IconButton(
              icon: const Icon(Icons.close, size: 20),
              tooltip: l.searchRecentRemove(q),
              onPressed: () => onRemove(q),
            ),
          ),
      ],
    );
  }
}

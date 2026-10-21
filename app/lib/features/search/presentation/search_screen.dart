import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
/// 키보드: ↓/↑ 로 결과를 고르고 Enter 로 열며, Esc 는 검색어를 지우고 비어 있으면 닫는다.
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

  /// 키보드로 고른 결과의 위치(보이는 목록 기준, 없으면 -1).
  int _highlight = -1;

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

  bool get _desktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  String get _query => _controller.text.trim();

  List<SearchHit> get _visible => _filter == null
      ? _results.hits
      : _results.hits.where((h) => h.kind == _filter).toList();

  void _onChanged(String text) {
    setState(() => _highlight = -1);
    _search(text);
  }

  Future<void> _search(String text) async {
    final seq = ++_seq;
    final results = await _repo.search(text);
    if (!mounted || seq != _seq) return;
    setState(() {
      _results = results;
      _resultQuery = text.trim();
      final n = _visible.length;
      if (_highlight >= n) _highlight = n - 1;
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
      _highlight = -1;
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

  /// 지금 보이는 결과(검색어가 비었으면 없음) — ↓/↑·Enter 가 고르는 대상.
  List<SearchHit> get _browsable =>
      _query.isEmpty ? const <SearchHit>[] : _visible;

  void _moveHighlight(int delta) {
    final n = _browsable.length;
    setState(() => _highlight = (_highlight + delta).clamp(-1, n - 1));
  }

  /// 고른 결과를 열거나, 고른 게 없으면 검색어만 최근 검색에 남긴다.
  void _submit(String text) {
    final visible = _browsable;
    if (_highlight >= 0 && _highlight < visible.length) {
      _open(visible[_highlight]);
    } else {
      _remember(text);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // 한글 조합 중이면 Enter·Esc 는 입력기 몫이다(글자를 확정한다).
    final value = _controller.value;
    if (value.isComposingRangeValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isMetaPressed ||
        keys.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (_controller.text.isNotEmpty) {
        _clear();
      } else {
        Navigator.maybePop(context);
      }
      return KeyEventResult.handled;
    }
    // Enter 는 검색 칸에 있을 때만 — 칩 등에 초점이 있으면 그쪽 동작을 둔다.
    // (↓/↑ 는 검색 칸의 줄 이동 동작을 [_ResultMoveAction] 이 대신한다.)
    if (!_fieldFocus.hasFocus) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) _submit(_controller.text);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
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
    // 데스크톱은 연 줄을 골라 둔다 — 시트를 닫고 ↓/↑ 로 그 자리에서 이어 간다.
    final at = _visible.indexOf(hit);
    if (_desktop && at >= 0) setState(() => _highlight = at);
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
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          title: Actions(
            actions: {
              ExtendSelectionVerticallyToAdjacentLineIntent: _ResultMoveAction(
                this,
              ),
            },
            child: TextField(
              controller: _controller,
              focusNode: _fieldFocus,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l.searchHint,
                border: InputBorder.none,
              ),
              onChanged: _onChanged,
              // 입력기가 Enter 를 먼저 받아 확정한 뒤 보내는 제출도 같은 일을 한다(데스크톱).
              // 휴대폰 자판의 검색 단추는 검색어만 남긴다.
              onSubmitted: _desktop ? _submit : _remember,
              // 데스크톱은 Enter 뒤에도 칸에 머문다(↓ 로 바로 결과를 고를 수 있게).
              onEditingComplete: _desktop ? () {} : null,
            ),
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
              onSelected: (k) => setState(() {
                _filter = k;
                _highlight = -1;
              }),
            ),
            Expanded(child: _body(context, l, query)),
          ],
        ),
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
          highlighted: i == _highlight,
          onTap: () => _open(visible[i]),
        );
      },
    );
  }
}

/// 검색 칸의 ↓/↑(줄 이동)를 결과 고르기로 바꾼다. 키 입력으로 오든 macOS 입력기가 한글을
/// 확정하며 보내는 moveDown:/moveUp: 으로 오든 같은 동작이다. 결과가 없거나 Shift 로
/// 범위를 넓힐 때는 원래 동작(커서 이동)을 그대로 쓴다.
class _ResultMoveAction
    extends ContextAction<ExtendSelectionVerticallyToAdjacentLineIntent> {
  _ResultMoveAction(this.state);

  final _SearchScreenState state;

  bool _browsing(ExtendSelectionVerticallyToAdjacentLineIntent intent) =>
      intent.collapseSelection && state._browsable.isNotEmpty;

  @override
  bool isEnabled(
    ExtendSelectionVerticallyToAdjacentLineIntent intent, [
    BuildContext? context,
  ]) => _browsing(intent) || (callingAction?.isEnabled(intent) ?? false);

  @override
  Object? invoke(
    ExtendSelectionVerticallyToAdjacentLineIntent intent, [
    BuildContext? context,
  ]) {
    if (_browsing(intent)) {
      state._moveHighlight(intent.forward ? 1 : -1);
      return null;
    }
    return callingAction?.invoke(intent);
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
class _ResultTile extends StatefulWidget {
  const _ResultTile({
    required this.hit,
    required this.query,
    required this.today,
    required this.locale,
    required this.highlighted,
    required this.onTap,
  });

  final SearchHit hit;
  final String query;
  final DateTime today;
  final String locale;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  State<_ResultTile> createState() => _ResultTileState();
}

class _ResultTileState extends State<_ResultTile> {
  @override
  void didUpdateWidget(covariant _ResultTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlighted && !oldWidget.highlighted) {
      // 키보드로 고른 줄이 화면 밖이면 그만큼만 굴린다(위·아래 어느 쪽이든).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        const duration = Duration(milliseconds: 100);
        Scrollable.ensureVisible(
          context,
          duration: duration,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
        Scrollable.ensureVisible(
          context,
          duration: duration,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final money = MoneyColors.of(context);
    final h = widget.hit;
    final mark = TextStyle(fontWeight: FontWeight.w800, color: scheme.primary);
    final parts = searchHitParts(
      l,
      h,
      today: widget.today,
      locale: widget.locale,
    );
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
          sub.addAll(highlightMatches(p.text, widget.query, highlight: mark));
        case SearchPartRole.plain:
          sub.add(TextSpan(text: p.text));
      }
    }
    return ListTile(
      selected: widget.highlighted,
      selectedColor: scheme.onSecondaryContainer,
      selectedTileColor: scheme.secondaryContainer,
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
              h.title.isEmpty ? '' : widget.query,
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
      onTap: widget.onTap,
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

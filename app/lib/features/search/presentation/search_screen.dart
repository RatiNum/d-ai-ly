import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/empty_state.dart';
import '../data/search_repository.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _repo = SearchRepository();
  List<SearchHit> _hits = const [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final hits = await _repo.search(q);
    if (mounted) setState(() => _hits = hits);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l.searchHint,
            border: InputBorder.none,
          ),
          onChanged: _search,
        ),
      ),
      body: _hits.isEmpty
          ? EmptyState(
              icon: Icons.search,
              title: l.searchTitle,
              subtitle: l.searchEmptySub,
            )
          : ListView.builder(
              itemCount: _hits.length,
              itemBuilder: (context, i) {
                final h = _hits[i];
                return ListTile(
                  leading: Chip(label: Text(_kindLabel(l, h.type))),
                  // 메모·분류가 모두 없는 수입·지출은 종류 이름으로 보인다.
                  title: Text(
                    h.title.isEmpty ? _kindLabel(l, h.type) : h.title,
                  ),
                  subtitle: Text(h.subtitle),
                );
              },
            ),
    );
  }
}

String _kindLabel(AppLocalizations l, String code) => switch (code) {
  'event' => l.kindEvent,
  'expense' => l.kindExpense,
  'income' => l.kindIncome,
  'goal' => l.kindGoal,
  'task' => l.kindTask,
  final c => c,
};

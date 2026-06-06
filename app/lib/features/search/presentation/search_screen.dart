import 'package:flutter/material.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '일정·지출·목표 검색',
            border: InputBorder.none,
          ),
          onChanged: _search,
        ),
      ),
      body: _hits.isEmpty
          ? const Center(child: Text('검색어를 입력하세요.'))
          : ListView.builder(
              itemCount: _hits.length,
              itemBuilder: (context, i) {
                final h = _hits[i];
                return ListTile(
                  leading: Chip(label: Text(h.type)),
                  title: Text(h.title),
                  subtitle: Text(h.subtitle),
                );
              },
            ),
    );
  }
}

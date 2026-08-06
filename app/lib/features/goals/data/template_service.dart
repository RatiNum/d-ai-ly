import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'coach_models.dart';

/// 목표 템플릿 라이브러리(assets/templates.json).
/// 두 층 설계: 목표의 행동 유형(type=habit/saving/project)과 별개로,
/// 세부 영역은 템플릿(category + template_key)으로 무한 확장한다.
/// create_goal 시 제목으로 매칭해 주차별 태스크를 즉시 제공(오프라인 가능).
class GoalTemplate {
  final String key;
  final String label;
  final String category; // 자격증 / 어학 / 운동 / 독서 ...
  final List<String> keywords;
  final int weeks;
  final List<GoalTask> tasks;

  const GoalTemplate({
    required this.key,
    required this.label,
    required this.category,
    required this.keywords,
    required this.weeks,
    required this.tasks,
  });
}

class TemplateService {
  TemplateService._();
  static final TemplateService instance = TemplateService._();

  Map<String, GoalTemplate>? _cache;

  Future<Map<String, GoalTemplate>> _load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/templates.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    _cache = json.map((key, value) {
      final m = value as Map<String, dynamic>;
      return MapEntry(
        key,
        GoalTemplate(
          key: key,
          label: m['label'] as String,
          category: (m['category'] as String?) ?? '기타',
          keywords: (m['keywords'] as List).cast<String>(),
          weeks: (m['weeks'] as num).toInt(),
          tasks: (m['tasks'] as List)
              .map(
                (t) => GoalTask(
                  weekNumber: (t['week'] as num).toInt(),
                  title: t['title'] as String,
                ),
              )
              .toList(),
        ),
      );
    });
    return _cache!;
  }

  /// 목표 제목에 키워드가 포함되면 해당 템플릿 반환. 없으면 null.
  Future<GoalTemplate?> match(String title) async {
    final all = await _load();
    final lower = title.toLowerCase();
    for (final t in all.values) {
      if (t.keywords.any((k) => lower.contains(k.toLowerCase()))) return t;
    }
    return null;
  }

  /// 전체 템플릿 목록(카테고리별 UI 등).
  Future<List<GoalTemplate>> all() async => (await _load()).values.toList();
}

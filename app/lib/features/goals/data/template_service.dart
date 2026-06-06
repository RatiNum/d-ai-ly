import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'coach_models.dart';

/// 자격증 등 표준 커리큘럼 템플릿(assets/cert_templates.json).
/// create_goal 시 제목으로 매칭해 주차별 태스크를 즉시 제공(오프라인 가능).
class CertTemplate {
  final String key;
  final String label;
  final List<String> keywords;
  final int weeks;
  final List<GoalTask> tasks;

  const CertTemplate({
    required this.key,
    required this.label,
    required this.keywords,
    required this.weeks,
    required this.tasks,
  });
}

class TemplateService {
  TemplateService._();
  static final TemplateService instance = TemplateService._();

  Map<String, CertTemplate>? _cache;

  Future<Map<String, CertTemplate>> _load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/cert_templates.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    _cache = json.map((key, value) {
      final m = value as Map<String, dynamic>;
      return MapEntry(
        key,
        CertTemplate(
          key: key,
          label: m['label'] as String,
          keywords: (m['keywords'] as List).cast<String>(),
          weeks: (m['weeks'] as num).toInt(),
          tasks: (m['tasks'] as List)
              .map((t) => GoalTask(
                    weekNumber: (t['week'] as num).toInt(),
                    title: t['title'] as String,
                  ))
              .toList(),
        ),
      );
    });
    return _cache!;
  }

  /// 목표 제목에 키워드가 포함되면 해당 템플릿 반환. 없으면 null.
  Future<CertTemplate?> match(String title) async {
    final all = await _load();
    final lower = title.toLowerCase();
    for (final t in all.values) {
      if (t.keywords.any((k) => lower.contains(k.toLowerCase()))) return t;
    }
    return null;
  }
}

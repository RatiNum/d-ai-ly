import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../l10n/app_localizations.dart';

/// 일정 분류 하나 — 이름과 색(2026-11-26). 회사 일정과 사적인 약속을 다른 색으로 보이게 한다.
@immutable
class EventCategory {
  const EventCategory({required this.key, this.name, required this.color});

  /// 일정 행의 category 칸에 들어가는 값. 기본 분류는 'work' 처럼 영어, 사용자가 더한 것은
  /// 'c1700000000000' 처럼 만든 때.
  final String key;

  /// 사용자가 붙인 이름. 기본 분류는 null 이고 화면 언어의 이름([label])으로 보인다.
  final String? name;
  final Color color;

  /// 보이는 이름 — 사용자가 붙인 이름, 없으면 기본 분류의 화면 언어 이름.
  String label(AppLocalizations l) =>
      name ??
      switch (key) {
        'work' => l.catWork,
        'social' => l.catSocial,
        'study' => l.catStudy,
        'health' => l.catHealth,
        'personal' => l.catPersonal,
        _ => key,
      };

  EventCategory copyWith({String? name, Color? color}) => EventCategory(
    key: key,
    name: name ?? this.name,
    color: color ?? this.color,
  );

  Map<String, Object> toJson() => {
    'key': key,
    'name': ?name,
    'color': color.toARGB32(),
  };

  static EventCategory? fromJson(Object? j) {
    if (j is! Map) return null;
    final key = j['key'] as String?;
    final name = (j['name'] as String?)?.trim();
    final color = j['color'];
    if (key == null || color is! int) return null;
    return EventCategory(
      key: key,
      name: (name == null || name.isEmpty) ? null : name,
      color: Color(color),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EventCategory &&
      other.key == key &&
      other.name == name &&
      other.color == color;

  @override
  int get hashCode => Object.hash(key, name, color);
}

/// 분류 색을 바탕에 옅게 섞은 색 — 글자는 onSurface 그대로 읽힌다.
Color categoryTint(BuildContext context, Color c) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Color.alphaBlend(
    c.withValues(alpha: dark ? 0.32 : 0.18),
    Theme.of(context).colorScheme.surface,
  );
}

/// 고를 수 있는 색 — 라이트·다크 어디서나 글자와 겹쳐도 읽히는 중간 밝기.
const eventCategoryPalette = <Color>[
  Color(0xFF3B82F6), // 파랑
  Color(0xFF10B981), // 초록
  Color(0xFFF59E0B), // 주황
  Color(0xFF8B5CF6), // 보라
  Color(0xFFEF4444), // 빨강
  Color(0xFFEC4899), // 분홍
  Color(0xFF14B8A6), // 청록
  Color(0xFF6B7280), // 회색
];

/// 처음 분류 — 이름은 화면 언어로 보인다([EventCategory.label]).
List<EventCategory> defaultEventCategories() => [
  EventCategory(key: 'work', color: eventCategoryPalette[0]),
  EventCategory(key: 'social', color: eventCategoryPalette[2]),
  EventCategory(key: 'study', color: eventCategoryPalette[3]),
  EventCategory(key: 'health', color: eventCategoryPalette[4]),
  EventCategory(key: 'personal', color: eventCategoryPalette[1]),
];

/// 고르지 않은 일정의 분류를 제목으로 짐작하는 말 — 기본 분류에만 있다(사용자가 지우면 그
/// 분류로는 짐작하지 않는다). 앞에 있는 분류가 이긴다('회의 약속' → 업무).
const _inferWords = <String, List<String>>{
  'work': [
    '회의',
    '미팅',
    '출근',
    '업무',
    '보고',
    '회사',
    '출장',
    '면접',
    '발표',
    '야근',
    '워크숍',
    '워크샵',
    '회식',
    '마감',
    '거래처',
    'meeting',
    'work',
    'interview',
  ],
  'study': [
    '수업',
    '강의',
    '공부',
    '시험',
    '과제',
    '학원',
    '스터디',
    '세미나',
    '레슨',
    '토익',
    '자격증',
    'class',
    'lecture',
    'study',
    'exam',
  ],
  'health': [
    '운동',
    '헬스',
    '요가',
    '필라테스',
    '병원',
    '치과',
    '진료',
    '검진',
    '러닝',
    '수영',
    '피티',
    'PT',
    '한의원',
    'gym',
    'doctor',
    'dentist',
    'workout',
  ],
  'social': [
    '약속',
    '모임',
    '친구',
    '데이트',
    '생일',
    '파티',
    '만남',
    '술',
    '동창',
    '결혼식',
    'dinner',
    'party',
    'date',
    'birthday',
  ],
};

/// 일정 행의 category 칸에 '분류 없음'을 직접 고른 값(짐작도 하지 않는다).
const eventCategoryNone = 'none';

/// [event] 의 분류 — 고른 것이 있으면 그것, 없으면 제목으로 짐작, '없음'을 골랐거나 짐작도
/// 안 되면 null.
EventCategory? categoryOf(
  Map<String, Object?> event,
  List<EventCategory> categories,
) {
  final stored = event['category'] as String?;
  if (stored == eventCategoryNone) return null;
  if (stored != null) {
    for (final c in categories) {
      if (c.key == stored) return c;
    }
  }
  return inferEventCategory(event['title'] as String? ?? '', categories);
}

/// 제목으로 분류를 짐작한다(기본 분류 중 아직 남아 있는 것만).
EventCategory? inferEventCategory(
  String title,
  List<EventCategory> categories,
) {
  final t = title.toLowerCase();
  if (t.trim().isEmpty) return null;
  for (final entry in _inferWords.entries) {
    if (!entry.value.any((w) => t.contains(w.toLowerCase()))) continue;
    for (final c in categories) {
      if (c.key == entry.key) return c;
    }
  }
  return null;
}

/// 분류 목록 — 기기에 저장한다. 처음에는 기본 분류(업무·약속·공부·건강·개인).
class EventCategoriesController extends StateNotifier<List<EventCategory>> {
  EventCategoriesController() : super(defaultEventCategories()) {
    _load();
  }

  static const _key = 'event_categories_v1';
  static const int maxCount = 10;

  Future<void> _load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null || !mounted) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      final loaded = [for (final j in list) ?EventCategory.fromJson(j)];
      if (loaded.isNotEmpty) state = loaded;
    } catch (e) {
      debugPrint('event categories load failed: $e');
    }
  }

  Future<void> _save() async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode([for (final c in state) c.toJson()]),
      );
    } catch (e) {
      debugPrint('event categories save failed: $e');
    }
  }

  Future<void> update(EventCategory c) async {
    state = [for (final x in state) x.key == c.key ? c : x];
    await _save();
  }

  /// 새 분류를 더한다(이름이 비면 무시, [maxCount] 개까지). 쓰지 않은 색부터 준다.
  Future<EventCategory?> add(String name, {DateTime? now}) async {
    final n = name.trim();
    if (n.isEmpty || state.length >= maxCount) return null;
    final used = {for (final c in state) c.color};
    final color = eventCategoryPalette.firstWhere(
      (p) => !used.contains(p),
      orElse: () =>
          eventCategoryPalette[state.length % eventCategoryPalette.length],
    );
    final c = EventCategory(
      key: 'c${(now ?? DateTime.now()).millisecondsSinceEpoch}',
      name: n,
      color: color,
    );
    state = [...state, c];
    await _save();
    return c;
  }

  /// 분류를 지운다. 그 분류였던 일정은 분류 없이 보인다(짐작으로 다른 분류가 붙을 수 있다).
  Future<void> remove(String key) async {
    state = [
      for (final c in state)
        if (c.key != key) c,
    ];
    await _save();
  }
}

final eventCategoriesProvider =
    StateNotifierProvider<EventCategoriesController, List<EventCategory>>(
      (ref) => EventCategoriesController(),
    );

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// 일정 간편 입력 1단계의 기본 제목 타일 — 자주 쓰는 제목 뒤에 이 순서로 보인다.
/// 이름은 l10n 이 맡고, 누르면 그 이름이 그대로 일정 제목이 된다.
enum EventTemplate {
  meeting(Icons.groups_rounded),
  appointment(Icons.handshake_rounded),
  meal(Icons.restaurant_rounded),
  workout(Icons.fitness_center_rounded),
  hospital(Icons.local_hospital_rounded),
  lesson(Icons.school_rounded),
  study(Icons.menu_book_rounded),
  birthday(Icons.cake_rounded),
  trip(Icons.flight_rounded),
  beauty(Icons.content_cut_rounded),
  shopping(Icons.shopping_bag_rounded),
  other(Icons.more_horiz_rounded);

  const EventTemplate(this.icon);

  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    EventTemplate.meeting => l.eventTemplateMeeting,
    EventTemplate.appointment => l.eventTemplateAppointment,
    EventTemplate.meal => l.eventTemplateMeal,
    EventTemplate.workout => l.eventTemplateWorkout,
    EventTemplate.hospital => l.eventTemplateHospital,
    EventTemplate.lesson => l.eventTemplateLesson,
    EventTemplate.study => l.eventTemplateStudy,
    EventTemplate.birthday => l.eventTemplateBirthday,
    EventTemplate.trip => l.eventTemplateTrip,
    EventTemplate.beauty => l.eventTemplateBeauty,
    EventTemplate.shopping => l.eventTemplateShopping,
    EventTemplate.other => l.eventTemplateOther,
  };

  /// 이 제목과 이름이 같은 템플릿 — 자주 쓰는 제목 타일이 같은 아이콘을 쓰게. 없으면 null.
  static EventTemplate? forTitle(AppLocalizations l, String title) {
    final t = title.trim();
    for (final e in values) {
      if (e.label(l) == t) return e;
    }
    return null;
  }
}

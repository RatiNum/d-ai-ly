// 일정 간편 입력의 기본 제목 타일 — 열두 개의 순서·이름(한국어·영어)과 제목으로 찾기.
import 'package:daily_app/features/calendar/data/event_templates.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('열두 개가 회의부터 기타까지 이 순서로, 한국어 이름을 가진다', () {
    final l = lookupAppLocalizations(const Locale('ko'));
    expect(EventTemplate.values, hasLength(12));
    expect(
      [for (final t in EventTemplate.values) t.label(l)],
      ['회의', '약속', '식사', '운동', '병원', '수업', '공부', '생일', '여행', '미용', '쇼핑', '기타'],
    );
  });

  test('영어 이름도 모두 있고 서로 다르다', () {
    final l = lookupAppLocalizations(const Locale('en'));
    final labels = [for (final t in EventTemplate.values) t.label(l)];
    expect(labels.toSet(), hasLength(12));
    expect(labels.first, 'Meeting');
    expect(labels.last, 'Other');
    expect(
      {for (final t in EventTemplate.values) t.icon},
      hasLength(12),
      reason: '아이콘이 겹치면 타일을 구별할 수 없다',
    );
  });

  test('제목으로 템플릿을 찾는다 — 같은 이름일 때만, 양끝 공백은 무시', () {
    final l = lookupAppLocalizations(const Locale('ko'));
    expect(EventTemplate.forTitle(l, '회의'), EventTemplate.meeting);
    expect(EventTemplate.forTitle(l, ' 운동 '), EventTemplate.workout);
    expect(EventTemplate.forTitle(l, '팀 회의'), isNull);
    expect(EventTemplate.forTitle(l, ''), isNull);
  });
}

// 목표 간편 만들기의 칩 → 제목·유형·마감·목표 금액. 고르지 않은 칩은 제목에서 빠지고, 마감은
// 템플릿만 제 길이가 기본이다. 한국어·영어 제목, 만·억 금액 표기, 번들 템플릿의 아이콘.
import 'package:daily_app/features/goals/data/coach_models.dart';
import 'package:daily_app/features/goals/data/goal_presets.dart';
import 'package:daily_app/features/goals/data/template_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _toeic = GoalTemplate(
  key: 'toeic',
  label: 'TOEIC',
  category: '어학',
  keywords: ['토익'],
  weeks: 6,
  tasks: [GoalTask(weekNumber: 1, title: '문법')],
);

const _cert = GoalTemplate(
  key: 'info_processing_engineer',
  label: '정보처리기사',
  category: '자격증',
  keywords: ['정처기'],
  weeks: 8,
  tasks: [GoalTask(weekNumber: 1, title: '1과목')],
);

void main() {
  final ko = lookupAppLocalizations(const Locale('ko'));
  final en = lookupAppLocalizations(const Locale('en'));
  String titleKo(GoalPreset p) => p.title(ko, korean: true);
  String titleEn(GoalPreset p) => p.title(en, korean: false);

  group('제목', () {
    test('템플릿은 제 이름, 토익은 고른 점수가 붙는다', () {
      expect(titleKo(const GoalPreset(template: _cert)), '정보처리기사');
      expect(titleKo(const GoalPreset(template: _toeic)), '토익');
      expect(
        titleKo(const GoalPreset(template: _toeic, score: 900)),
        '토익 900점',
      );
      expect(
        titleEn(const GoalPreset(template: _toeic, score: 800)),
        'TOEIC 800',
      );
      expect(
        titleKo(const GoalPreset(template: _cert, score: 900)),
        '정보처리기사',
        reason: '점수는 토익에만',
      );
    });

    test('습관은 빈도 · 한 번에 · 활동 순서로, 고르지 않은 칸은 빠진다', () {
      const daily30 = GoalPreset(
        kind: GoalPresetKind.workout,
        frequency: HabitFrequency.daily,
        amount: HabitAmount.minutes(30),
      );
      expect(titleKo(daily30), '매일 30분 운동');
      expect(titleEn(daily30), 'Exercise 30 min daily');
      const study = GoalPreset(
        kind: GoalPresetKind.study,
        frequency: HabitFrequency.three,
        amount: HabitAmount.minutes(60),
      );
      expect(titleKo(study), '주 3회 1시간 공부');
      expect(titleEn(study), 'Study 1 hr 3x a week');
      expect(
        titleKo(
          const GoalPreset(
            kind: GoalPresetKind.reading,
            frequency: HabitFrequency.daily,
            amount: HabitAmount.chapters(1),
          ),
        ),
        '매일 1장 독서',
      );
      expect(
        titleEn(
          const GoalPreset(
            kind: GoalPresetKind.reading,
            frequency: HabitFrequency.five,
            amount: HabitAmount.pages(10),
          ),
        ),
        'Read 10 pages 5x a week',
      );
      expect(
        titleKo(
          const GoalPreset(
            kind: GoalPresetKind.workout,
            frequency: HabitFrequency.two,
          ),
        ),
        '주 2회 운동',
      );
      expect(
        titleKo(
          const GoalPreset(
            kind: GoalPresetKind.reading,
            amount: HabitAmount.pages(30),
          ),
        ),
        '30쪽 독서',
      );
      expect(titleKo(const GoalPreset(kind: GoalPresetKind.study)), '공부 습관');
      expect(
        titleEn(const GoalPreset(kind: GoalPresetKind.workout)),
        'Exercise habit',
      );
    });

    test('저축은 목적 + 금액, 기타는 금액만', () {
      const trip = GoalPreset(
        kind: GoalPresetKind.saving,
        purpose: SavingPurpose.trip,
        target: 1000000,
      );
      expect(titleKo(trip), '여행 자금 100만 원');
      expect(titleEn(trip), 'Travel fund ₩1,000,000');
      expect(
        titleKo(
          const GoalPreset(
            kind: GoalPresetKind.saving,
            purpose: SavingPurpose.emergency,
            target: 3000000,
          ),
        ),
        '비상금 300만 원',
      );
      const other = GoalPreset(
        kind: GoalPresetKind.saving,
        purpose: SavingPurpose.other,
        target: 500000,
      );
      expect(titleKo(other), '50만 원 모으기');
      expect(titleEn(other), 'Save ₩500,000');
      expect(
        titleKo(const GoalPreset(kind: GoalPresetKind.saving, target: 300000)),
        '30만 원 모으기',
      );
      expect(
        titleKo(
          const GoalPreset(
            kind: GoalPresetKind.saving,
            purpose: SavingPurpose.gift,
          ),
        ),
        '선물 자금',
        reason: '금액을 고르기 전',
      );
    });

    test('시험·자격증과 프로젝트는 고칠 수 있는 기본 제목', () {
      expect(titleKo(const GoalPreset(kind: GoalPresetKind.exam)), '시험 준비');
      expect(
        titleKo(const GoalPreset(kind: GoalPresetKind.project)),
        '프로젝트 완성',
      );
      expect(titleEn(const GoalPreset(kind: GoalPresetKind.exam)), 'Exam prep');
    });
  });

  test('유형 — 템플릿·시험·프로젝트는 project, 습관 셋은 habit, 저축은 saving', () {
    expect(const GoalPreset(template: _toeic).type, 'project');
    expect(const GoalPreset(kind: GoalPresetKind.exam).type, 'project');
    expect(const GoalPreset(kind: GoalPresetKind.project).type, 'project');
    for (final k in [
      GoalPresetKind.workout,
      GoalPresetKind.study,
      GoalPresetKind.reading,
    ]) {
      expect(GoalPreset(kind: k).type, 'habit', reason: k.name);
    }
    expect(const GoalPreset(kind: GoalPresetKind.saving).type, 'saving');
  });

  test('목표 금액은 저축에만 실리고, 저축은 금액을 골라야 만들 수 있다', () {
    const none = GoalPreset(kind: GoalPresetKind.saving);
    expect(none.ready, isFalse);
    expect(none.targetValue, isNull);
    const some = GoalPreset(kind: GoalPresetKind.saving, target: 210000);
    expect(some.ready, isTrue);
    expect(some.targetValue, 210000);
    expect(const GoalPreset(kind: GoalPresetKind.workout).ready, isTrue);
    expect(
      const GoalPreset(kind: GoalPresetKind.workout, target: 5000).targetValue,
      isNull,
    );
  });

  test('빈도 힌트는 습관만 서버로 간다', () {
    expect(
      const GoalPreset(
        kind: GoalPresetKind.workout,
        frequency: HabitFrequency.daily,
      ).frequencyKey,
      'daily',
    );
    expect(
      [for (final f in HabitFrequency.values) f.key],
      ['daily', '5x_week', '3x_week', '2x_week'],
    );
    expect(
      const GoalPreset(
        template: _toeic,
        frequency: HabitFrequency.three,
      ).frequencyKey,
      isNull,
    );
    expect(const GoalPreset(kind: GoalPresetKind.workout).frequencyKey, isNull);
  });

  group('기간', () {
    final today = DateTime(2026, 10, 23); // 금요일

    test('N주 칩은 오늘부터 N주 뒤 같은 요일이 마감이고, 계획 주 수도 N', () {
      final d = deadlineAfterWeeks(today, 4);
      expect(d, DateTime(2026, 11, 20));
      expect(goalWeeksUntil(today, d), 4);
      expect(
        GoalPreset(kind: GoalPresetKind.exam, deadline: d).deadlineKey,
        '2026-11-20',
      );
      expect(deadlineAfterWeeks(today, 12), DateTime(2027, 1, 15));
      expect(const GoalPreset(kind: GoalPresetKind.exam).deadlineKey, isNull);
    });

    test('고른 날짜는 남은 날을 7로 올려 주로 센다(최소 1주)', () {
      expect(goalWeeksUntil(today, DateTime(2026, 10, 26)), 1);
      expect(goalWeeksUntil(today, DateTime(2026, 10, 31)), 2);
      expect(goalWeeksUntil(today, DateTime(2026, 12, 31)), 10);
      expect(goalWeeksUntil(today, today), 1);
    });

    test('기간 칩 — 템플릿 길이가 없으면 제자리에 끼운다', () {
      expect(goalWeeksFor(null), [2, 4, 8, 12]);
      expect(goalWeeksFor(_toeic), [2, 4, 6, 8, 12]);
      expect(goalWeeksFor(_cert), [2, 4, 8, 12]);
    });
  });

  test('한 번에 칩 — 책은 쪽·장, 그 밖은 시간', () {
    expect(
      [for (final a in habitAmountsFor(GoalPresetKind.reading)) a.label(ko)],
      ['10쪽', '30쪽', '1장'],
    );
    expect(
      [for (final a in habitAmountsFor(GoalPresetKind.workout)) a.label(ko)],
      ['10분', '30분', '1시간'],
    );
    expect(
      [for (final a in habitAmountsFor(GoalPresetKind.study)) a.label(en)],
      ['10 min', '30 min', '1 hr'],
    );
    expect(
      [for (final a in habitAmountsFor(GoalPresetKind.reading)) a.label(en)],
      ['10 pages', '30 pages', '1 chapter'],
    );
    expect(const HabitAmount.minutes(30), const HabitAmount.minutes(30));
    expect(
      const HabitAmount.pages(30) == const HabitAmount.minutes(30),
      isFalse,
    );
  });

  test('빈도 칩 — 매일 · 주 5회 · 주 3회 · 주 2회', () {
    expect(
      [for (final f in HabitFrequency.values) f.chip(ko)],
      ['매일', '주 5회', '주 3회', '주 2회'],
    );
    expect(
      [for (final f in HabitFrequency.values) f.chip(en)],
      ['Daily', '5x a week', '3x a week', '2x a week'],
    );
  });

  test('금액 표기 — 만·억으로 끊고, 영어는 원화 기호', () {
    expect(
      [for (final t in savingTargets) goalWonLabel(ko, t, korean: true)],
      ['10만 원', '30만 원', '50만 원', '100만 원', '300만 원'],
    );
    expect(goalWonLabel(ko, 100000000, korean: true), '1억 원');
    expect(goalWonLabel(ko, 120000000, korean: true), '1억 2,000만 원');
    expect(goalWonLabel(ko, 12500, korean: true), '1만 2,500원');
    expect(goalWonLabel(ko, 0, korean: true), '0원');
    expect(goalWonLabel(en, 1000000, korean: false), '₩1,000,000');
  });

  test('종류 이름은 두 언어 모두 있고 아이콘이 겹치지 않는다', () {
    expect(
      [for (final k in GoalPresetKind.values) k.label(ko)],
      ['시험·자격증', '운동 습관', '공부 습관', '독서', '저축', '프로젝트'],
    );
    expect({
      for (final k in GoalPresetKind.values) k.label(en),
    }, hasLength(GoalPresetKind.values.length));
    expect({
      for (final k in GoalPresetKind.values) k.icon,
    }, hasLength(GoalPresetKind.values.length));
  });

  testWidgets('번들 템플릿 일곱 개 — 분류마다 아이콘 하나, 토익은 6주', (tester) async {
    final all = await tester.runAsync(TemplateService.instance.all);
    expect(all!.map((t) => t.label), [
      '정보처리기사',
      'TOEIC',
      '한국사능력검정',
      '영어 회화',
      '5km 러닝',
      '다이어트',
      '독서 습관',
    ]);
    final byCategory = <String, IconData>{};
    for (final t in all) {
      final icon = goalTemplateIcon(t);
      expect(icon, isNot(Icons.flag_rounded), reason: '${t.category} 아이콘이 없다');
      expect(byCategory.putIfAbsent(t.category, () => icon), icon);
    }
    expect(byCategory.values.toSet(), hasLength(byCategory.length));
    final toeic = all.firstWhere((t) => t.key == toeicTemplateKey);
    expect(goalWeeksFor(toeic), [2, 4, 6, 8, 12]);
  });
}

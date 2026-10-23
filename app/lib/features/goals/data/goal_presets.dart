import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import 'template_service.dart';

/// 목표 간편 만들기의 칩과 제목.
///
/// 1단계에서 템플릿이나 종류를 고르고 2단계 칩으로 기간·빈도·양·금액을 고르면, 여기서
/// 제목·유형·마감·목표 금액이 나온다. 고르지 않은 것은 제목에서 빠지고 마감도 비워 둔다
/// (지어내지 않는다). 기본 기간은 템플릿만 있다 — 그 커리큘럼의 길이다.

/// 번들 템플릿(assets/templates.json) — 1단계 타일의 앞줄.
final goalTemplatesProvider = FutureProvider<List<GoalTemplate>>(
  (ref) => TemplateService.instance.all(),
);

/// 템플릿 분류(자격증·어학·운동·독서)마다 타일 아이콘 하나.
IconData goalTemplateIcon(GoalTemplate t) => switch (t.category) {
  '자격증' => Icons.workspace_premium_rounded,
  '어학' => Icons.translate_rounded,
  '운동' => Icons.directions_run_rounded,
  '독서' => Icons.menu_book_rounded,
  _ => Icons.flag_rounded,
};

/// 목표 점수 칸이 붙는 템플릿과 그 점수.
const toeicTemplateKey = 'toeic';
const toeicScores = [700, 800, 900];

/// 기간 칩(주).
const goalWeekChoices = [2, 4, 8, 12];

/// 기간 칩 — 템플릿이면 그 길이(기본값)도 제자리에 끼운다(토익 6주).
List<int> goalWeeksFor(GoalTemplate? template) {
  final weeks = template?.weeks;
  if (weeks == null || weeks <= 0 || goalWeekChoices.contains(weeks)) {
    return goalWeekChoices;
  }
  return [...goalWeekChoices, weeks]..sort();
}

/// 오늘부터 [weeks]주 뒤(같은 요일) — 기간 칩이 정하는 마감.
DateTime deadlineAfterWeeks(DateTime today, int weeks) =>
    DateTime(today.year, today.month, today.day + weeks * 7);

/// 마감까지 몇 주 계획인가 — 서버 분해·템플릿 배치와 같은 계산(남은 일수를 7로 올림,
/// 최소 1주).
int goalWeeksUntil(DateTime today, DateTime deadline) {
  final days = daysUntil(deadline, from: today);
  return days <= 0 ? 1 : (days + 6) ~/ 7;
}

/// 템플릿이 아닌 종류 — 1단계에서 템플릿 뒤에 이 순서로 보인다.
enum GoalPresetKind {
  exam(Icons.assignment_rounded),
  workout(Icons.fitness_center_rounded),
  study(Icons.school_rounded),
  reading(Icons.auto_stories_rounded),
  saving(Icons.savings_rounded),
  project(Icons.rocket_launch_rounded);

  const GoalPresetKind(this.icon);

  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    GoalPresetKind.exam => l.goalKindExam,
    GoalPresetKind.workout => l.goalKindWorkout,
    GoalPresetKind.study => l.goalKindStudy,
    GoalPresetKind.reading => l.goalKindReading,
    GoalPresetKind.saving => l.typeSaving,
    GoalPresetKind.project => l.typeProject,
  };

  /// 목표 유형(goals.type) — 진척을 세는 방식이 갈린다.
  String get type => switch (this) {
    GoalPresetKind.workout ||
    GoalPresetKind.study ||
    GoalPresetKind.reading => 'habit',
    GoalPresetKind.saving => 'saving',
    GoalPresetKind.exam || GoalPresetKind.project => 'project',
  };

  bool get isHabit => type == 'habit';

  /// 습관 제목의 끝말('매일 30분 운동'의 '운동').
  String activity(AppLocalizations l) => switch (this) {
    GoalPresetKind.study => l.goalActStudy,
    GoalPresetKind.reading => l.goalActReading,
    _ => l.goalActWorkout,
  };
}

/// 습관 빈도 — 서버 분해에는 빈도 힌트([key])로 간다.
enum HabitFrequency {
  daily('daily', 7),
  five('5x_week', 5),
  three('3x_week', 3),
  two('2x_week', 2);

  const HabitFrequency(this.key, this.perWeek);

  final String key;
  final int perWeek;

  /// 칩 이름('매일' · '주 3회').
  String chip(AppLocalizations l) =>
      this == HabitFrequency.daily ? l.repeatDaily : l.goalFreqWeekly(perWeek);

  /// 제목 속 낱말 — 영어는 소문자('daily').
  String inTitle(AppLocalizations l) => this == HabitFrequency.daily
      ? l.goalFreqDaily
      : l.goalFreqWeekly(perWeek);
}

enum HabitUnit { minutes, pages, chapters }

/// 한 번에 하는 양 — 운동·공부는 시간, 독서는 쪽·장.
@immutable
class HabitAmount {
  const HabitAmount.minutes(this.value) : unit = HabitUnit.minutes;
  const HabitAmount.pages(this.value) : unit = HabitUnit.pages;
  const HabitAmount.chapters(this.value) : unit = HabitUnit.chapters;

  final HabitUnit unit;
  final int value;

  String label(AppLocalizations l) => switch (unit) {
    HabitUnit.minutes when value % 60 == 0 => l.lengthHours(value ~/ 60),
    HabitUnit.minutes => l.lengthMinutes(value),
    HabitUnit.pages => l.goalAmountPages(value),
    HabitUnit.chapters => l.goalAmountChapters(value),
  };

  @override
  bool operator ==(Object other) =>
      other is HabitAmount && other.unit == unit && other.value == value;

  @override
  int get hashCode => Object.hash(unit, value);
}

/// 그 종류의 '한 번에' 칩 — 책은 10쪽 · 30쪽 · 1장, 그 밖은 10분 · 30분 · 1시간.
List<HabitAmount> habitAmountsFor(GoalPresetKind kind) =>
    kind == GoalPresetKind.reading
    ? const [
        HabitAmount.pages(10),
        HabitAmount.pages(30),
        HabitAmount.chapters(1),
      ]
    : const [
        HabitAmount.minutes(10),
        HabitAmount.minutes(30),
        HabitAmount.minutes(60),
      ];

/// 저축 목적.
enum SavingPurpose {
  trip,
  emergency,
  gadget,
  gift,
  other;

  String chip(AppLocalizations l) => switch (this) {
    SavingPurpose.trip => l.goalPurposeTrip,
    SavingPurpose.emergency => l.goalPurposeEmergency,
    SavingPurpose.gadget => l.goalPurposeGadget,
    SavingPurpose.gift => l.goalPurposeGift,
    SavingPurpose.other => l.goalPurposeOther,
  };

  /// 제목 머리('여행 자금'). 기타는 머리 없이 금액만('100만 원 모으기').
  String? stem(AppLocalizations l) => switch (this) {
    SavingPurpose.trip => l.goalSavingTrip,
    SavingPurpose.emergency => l.goalSavingEmergency,
    SavingPurpose.gadget => l.goalSavingGadget,
    SavingPurpose.gift => l.goalSavingGift,
    SavingPurpose.other => null,
  };
}

/// 목표 금액 칩(원).
const savingTargets = [100000, 300000, 500000, 1000000, 3000000];

/// '금액 고르기'의 더하기 버튼(원) — 가계부 간편 입력과 같은 결.
const savingSteps = [10000, 100000, 1000000];

/// 목표 금액 표기 — 한국어는 만·억으로 끊고('100만 원', '1억 2,000만 원'), 그 밖은 '₩1,000,000'.
String goalWonLabel(AppLocalizations l, int won, {required bool korean}) {
  if (!korean || won <= 0) return l.amountWon(won);
  final nf = NumberFormat.decimalPattern('ko');
  final eok = won ~/ 100000000;
  final man = won % 100000000 ~/ 10000;
  final rest = won % 10000;
  final units = [
    if (eok > 0) '${nf.format(eok)}억',
    if (man > 0) '${nf.format(man)}만',
  ].join(' ');
  if (rest == 0) return '$units 원';
  return units.isEmpty ? l.amountWon(won) : '$units ${nf.format(rest)}원';
}

/// 간편 만들기에서 지금까지 고른 것 — 템플릿이나 종류 중 하나와 그 칩들.
@immutable
class GoalPreset {
  const GoalPreset({
    this.template,
    this.kind,
    this.deadline,
    this.score,
    this.frequency,
    this.amount,
    this.purpose,
    this.target = 0,
  }) : assert((template == null) != (kind == null), '템플릿이나 종류 중 하나');

  final GoalTemplate? template;
  final GoalPresetKind? kind;

  /// 마감(그날 0시). null 이면 마감 없이 — 서버가 기본 길이로 나눈다.
  final DateTime? deadline;

  /// 토익 목표 점수.
  final int? score;
  final HabitFrequency? frequency;
  final HabitAmount? amount;
  final SavingPurpose? purpose;

  /// 저축 목표 금액(원). 0 이면 아직 고르지 않았다.
  final int target;

  /// 템플릿(커리큘럼)은 기한 프로젝트다 — 입력바가 템플릿을 찾았을 때와 같다.
  String get type => template != null ? 'project' : kind!.type;

  /// 계획을 만들 수 있는가 — 저축은 목표 금액이 있어야 한다(없으면 진척이 늘 0%).
  bool get ready => type != 'saving' || target > 0;

  String? get deadlineKey => deadline == null ? null : ymd(deadline!);

  double? get targetValue =>
      type == 'saving' && target > 0 ? target.toDouble() : null;

  /// 서버 분해의 빈도 힌트 — 습관만.
  String? get frequencyKey => kind?.isHabit == true ? frequency?.key : null;

  /// 고른 칩으로 지은 제목('매일 30분 운동', '여행 자금 100만 원', '토익 900점').
  String title(AppLocalizations l, {required bool korean}) {
    final t = template;
    if (t != null) {
      if (t.key != toeicTemplateKey) return t.label;
      final s = score;
      return s == null ? l.goalToeicName : l.goalTitleScore(l.goalToeicName, s);
    }
    final k = kind!;
    switch (k) {
      case GoalPresetKind.exam:
        return l.goalTitleExam;
      case GoalPresetKind.project:
        return l.goalTitleProject;
      case GoalPresetKind.workout ||
          GoalPresetKind.study ||
          GoalPresetKind.reading:
        if (frequency == null && amount == null) return k.label(l);
        return _tidy(
          l.goalTitleHabit(
            frequency?.inTitle(l) ?? '',
            amount?.label(l) ?? '',
            k.activity(l),
          ),
        );
      case GoalPresetKind.saving:
        final stem = purpose?.stem(l);
        if (target <= 0) return stem ?? k.label(l);
        final won = goalWonLabel(l, target, korean: korean);
        return stem == null
            ? l.goalTitleSaveAmount(won)
            : l.goalTitleSaving(stem, won);
    }
  }
}

/// 빈 자리가 남긴 겹친 공백을 하나로.
String _tidy(String s) => s.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

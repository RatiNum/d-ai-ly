import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import 'coach_tour.dart';

/// 탭마다 짚을 것(2026-11-26).
///
/// 홈은 입력바를 처음부터 자세히(입력창·붙여넣기·+·사진·마이크) 짚은 뒤 홈 카드 둘(오늘 요약과
/// 기분, 레벨과 XP)을 짚는다. 다른 탭은 그 탭에서 달라지는 것만 — 목표: 목표 문장·+ 목표
/// 만들기, 캘린더: 보는 방식(월·주·3일·목록)·일정 문장·시간표 사진, 가계부: 보는 방식(내역·
/// 달력·카테고리·주간)·수입/지출 거르기·+ 지출·영수증 사진. 화면에 없는 대상(사진 버튼이 없는
/// 기기 등)은 건너뛴다.
List<CoachStep> coachStepsFor(String tab, CoachTargets t, AppLocalizations l) =>
    switch (tab) {
      'goals' => [
        CoachStep(
          target: t.bar,
          icon: Icons.flag_outlined,
          title: l.coachGoalsInputTitle,
          body: l.coachGoalsInputBody,
          examples: [l.coachGoalsInputEx1, l.coachGoalsInputEx2],
        ),
        CoachStep(
          target: t.plus,
          icon: Icons.add_rounded,
          title: l.coachGoalsPlusTitle,
          body: l.coachGoalsPlusBody,
        ),
      ],
      'calendar' => [
        CoachStep(
          target: t.anchor('calendar.view'),
          icon: Icons.view_week_outlined,
          title: l.coachCalViewTitle,
          body: l.coachCalViewBody,
        ),
        CoachStep(
          target: t.bar,
          icon: Icons.event_outlined,
          title: l.coachCalInputTitle,
          body: l.coachCalInputBody,
          examples: [l.coachCalInputEx1, l.coachCalInputEx2],
        ),
        CoachStep(
          target: t.photo,
          icon: Icons.photo_camera_outlined,
          title: l.coachCalPhotoTitle,
          body: l.coachCalPhotoBody,
        ),
      ],
      'expenses' => [
        CoachStep(
          target: t.anchor('expenses.view'),
          icon: Icons.bar_chart_outlined,
          title: l.coachMoneyViewTitle,
          body: l.coachMoneyViewBody,
        ),
        CoachStep(
          target: t.anchor('expenses.filter'),
          icon: Icons.filter_alt_outlined,
          title: l.coachMoneyFilterTitle,
          body: l.coachMoneyFilterBody,
        ),
        CoachStep(
          target: t.plus,
          icon: Icons.add_rounded,
          title: l.coachMoneyPlusTitle,
          body: l.coachMoneyPlusBody,
        ),
        CoachStep(
          target: t.photo,
          icon: Icons.receipt_long_outlined,
          title: l.coachMoneyPhotoTitle,
          body: l.coachMoneyPhotoBody,
        ),
      ],
      _ => [
        CoachStep(
          target: t.bar,
          icon: Icons.short_text_rounded,
          title: l.coachInputTitle,
          body: l.coachInputBody,
          examples: [l.coachInputEx1, l.coachInputEx2],
        ),
        CoachStep(
          target: t.bar,
          icon: Icons.content_paste_rounded,
          title: l.coachPasteTitle,
          body: l.coachPasteBody,
        ),
        CoachStep(
          target: t.plus,
          icon: Icons.add_rounded,
          title: l.coachPlusTitle,
          body: l.coachPlusBody,
        ),
        CoachStep(
          target: t.photo,
          icon: Icons.photo_camera_outlined,
          title: l.coachPhotoTitle,
          body: l.coachPhotoBody,
        ),
        CoachStep(
          target: t.mic,
          icon: Icons.mic_none_rounded,
          title: l.coachMicTitle,
          body: l.coachMicBody,
        ),
        CoachStep(
          target: t.anchor('home.hero'),
          icon: Icons.wb_sunny_outlined,
          title: l.coachHeroTitle,
          body: l.coachHeroBody,
        ),
        CoachStep(
          target: t.anchor('home.level'),
          icon: Icons.emoji_events_outlined,
          title: l.coachLevelTitle,
          body: l.coachLevelBody,
        ),
      ],
    };

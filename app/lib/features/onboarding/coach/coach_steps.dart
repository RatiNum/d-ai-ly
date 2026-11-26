import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import 'coach_tour.dart';

/// 탭마다 짚을 것(2026-11-26).
///
/// 홈은 입력바 네 가지를 처음부터 자세히(입력창·붙여넣기·+·사진·마이크), 다른 탭은 그 탭에서
/// 달라지는 것만 짧게 짚는다(목표: 목표 문장·+ 목표 만들기, 캘린더: 일정 문장·시간표 사진,
/// 가계부: + 지출·영수증 사진). 사진 버튼이 없는 기기에서는 그 단계를 건너뛴다.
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
      ],
    };

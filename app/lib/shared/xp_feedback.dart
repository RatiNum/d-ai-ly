import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import 'app_snack.dart';

/// 태스크/목표 완료 직후 '+XP' 보상 스낵바(Todoist Karma 감각).
/// 목표 태스크 행·홈 오늘 카드 등 완료 지점이 공용으로 호출한다.
void showXpSnack(BuildContext context, {required bool goalCompleted}) {
  final l = AppLocalizations.of(context)!;
  // 목표 완주는 더 강한 햅틱으로 격을 구분(태스크 탭 자체의 light 는 RoundCheck 담당).
  if (goalCompleted) HapticFeedback.mediumImpact();
  // 연타 시 스낵바 큐가 적체되지 않도록 이전 것을 먼저 걷어낸다(replace).
  // 보상 알림은 짧게 — 다음 완료를 가리지 않게 1.8초.
  showAppSnackOf(
    context,
    goalCompleted ? l.goalDoneXp : l.taskDoneXp,
    duration: const Duration(milliseconds: 1800),
    replace: true,
  );
}

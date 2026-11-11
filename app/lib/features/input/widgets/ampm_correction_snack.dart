import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/alarm_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/korean_josa.dart';
import '../data/ampm_correction.dart';

/// 시각 모호성 3층 — 규칙이 오전/오후를 고른 시각은 "…으로 등록했어요" 와 함께
/// 반대편으로 뒤집는 원탭 액션을 띄운다. 되묻지 않고 저장했으니 정정 비용은
/// 한 번의 터치여야 한다. 첫 항목만 다룬다(한 문장에 시각 하나가 보통이고,
/// 여럿이면 규칙이 애초에 플래그를 붙이지 않는다).
///
/// 입력바와 하루 한 줄 일기가 함께 쓴다. 일기 시트는 저장하자마자 닫히므로 위젯의
/// ref 대신 [container]·[messenger] 를 받는다 — 둘 다 시트보다 오래 산다.
///
/// [message] 가 있으면 그 문장(입력바의 결과 문장 "내일 오후 8:00 약속 일정을 넣었어요")을
/// 본문으로 쓴다 — 저장한 시각이 문장에 이미 있고, 버튼이 반대편을 말해 준다.
/// 오전/오후 정정 스낵바가 떠 있는 시간.
const ampmCorrectionShown = Duration(seconds: 15);

void showAmpmCorrection({
  required ScaffoldMessengerState messenger,
  required ProviderContainer container,
  required AppLocalizations l,
  required bool korean,
  required List<AmbiguousTime> ambiguous,
  required String inputText,
  String? message,
  VoidCallback? onDetails,
}) {
  if (ambiguous.isEmpty) return;
  final a = ambiguous.first;
  // 스크린리더 예외는 showAppSnack 이 맡는다. 정정 버튼은 보통 스낵바(6초)보다 오래 둔다 —
  // 말하면서 누르는 시연자도, 결과를 읽고 나서 누르는 사용자도 놓치지 않게(11-11 리허설 관찰 1).
  // 근거 보기는 본문 아래 링크다 — 버튼 자리는 정정이 쓴다.
  showAppSnack(
    messenger,
    duration: ampmCorrectionShown,
    message ??
        (a.isPm ? l.ampmRegisteredPm(a.hour12) : l.ampmRegisteredAm(a.hour12)),
    replace: true,
    detailsLabel: onDetails == null ? null : l.evOpen,
    onDetails: onDetails,
    actionLabel: a.isPm ? l.ampmToAm : l.ampmToPm,
    onAction: () async {
      try {
        final next = await container
            .read(ampmCorrectionServiceProvider)
            .flip(a, inputText: inputText);
        if (a.kind == 'calendar') invalidateCalendarRelatedIn(container);
        if (a.kind == 'alarm') {
          // 맞춘 알람 목록도 정정한 시각으로(기록은 부가 정보라 기다리지 않는다).
          unawaited(
            container.read(alarmStoreProvider).updateTime(a.id, next.time),
          );
        }
        // 다음 제출부터 배운 선호가 적용되도록 캐시를 버린다.
        container.invalidate(ampmPreferenceProvider);
        // 영문 로케일은 조사 자리가 비어 있다(빈 문자열).
        final particle = korean ? josaRoForTime(next.time) : '';
        showAppSnack(messenger, l.ampmChanged(next.time, particle));
      } catch (e) {
        debugPrint('ampm flip error: $e');
        showAppSnack(messenger, l.errorMsg, tone: SnackTone.error);
      }
    },
  );
}

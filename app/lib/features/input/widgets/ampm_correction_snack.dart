import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/korean_josa.dart';
import '../data/ampm_correction.dart';

/// 시각 모호성 3층 — 규칙이 오전/오후를 고른 시각은 "…으로 등록했어요" 와 함께
/// 반대편으로 뒤집는 원탭 액션을 띄운다. 되묻지 않고 저장했으니 정정 비용은
/// 한 번의 터치여야 한다. 첫 항목만 다룬다(한 문장에 시각 하나가 보통이고,
/// 여럿이면 규칙이 애초에 플래그를 붙이지 않는다).
///
/// 입력바와 하루 한 줄 일기가 함께 쓴다. 일기 시트는 저장하자마자 닫히므로 위젯의
/// ref 대신 [container]·[messenger] 를 받는다 — 둘 다 시트보다 오래 산다.
void showAmpmCorrection({
  required ScaffoldMessengerState messenger,
  required ProviderContainer container,
  required AppLocalizations l,
  required bool korean,
  required List<AmbiguousTime> ambiguous,
  required String inputText,
}) {
  if (ambiguous.isEmpty) return;
  final a = ambiguous.first;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        a.isPm ? l.ampmRegisteredPm(a.hour12) : l.ampmRegisteredAm(a.hour12),
      ),
      duration: const Duration(seconds: 6),
      // 버튼이 있으면 SDK 기본값이 '안 닫힘'이다 — 6초 뒤 닫는다(10-06 리허설 결함 3).
      persist: false,
      action: SnackBarAction(
        label: a.isPm ? l.ampmToAm : l.ampmToPm,
        onPressed: () async {
          try {
            final next = await container
                .read(ampmCorrectionServiceProvider)
                .flip(a, inputText: inputText);
            if (a.kind == 'calendar') invalidateCalendarRelatedIn(container);
            // 다음 제출부터 배운 선호가 적용되도록 캐시를 버린다.
            container.invalidate(ampmPreferenceProvider);
            // 영문 로케일은 조사 자리가 비어 있다(빈 문자열).
            final particle = korean ? josaRoForTime(next.time) : '';
            messenger.showSnackBar(
              SnackBar(content: Text(l.ampmChanged(next.time, particle))),
            );
          } catch (e) {
            debugPrint('ampm flip error: $e');
            messenger.showSnackBar(
              SnackBar(content: Text(l.errorMsg), backgroundColor: Colors.red),
            );
          }
        },
      ),
    ),
  );
}

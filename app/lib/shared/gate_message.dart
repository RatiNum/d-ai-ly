import 'package:flutter/material.dart';

import '../core/network/gate_denied.dart';
import '../l10n/app_localizations.dart';

/// 게이트 거부 → 사용자 문구. 초기화 시각은 서버가 UTC ISO 로 주므로 **반드시
/// 로컬로** 바꿔 표시한다(자정 UTC = 한국 09:00).
String gateMessage(BuildContext context, GateDenied gate) {
  final l = AppLocalizations.of(context)!;
  final at = gate.resetsAt?.toLocal();
  switch (gate.reason) {
    case GateReason.limitDaily:
      final time = at == null ? '' : TimeOfDay.fromDateTime(at).format(context);
      return l.gateLimitDaily(time);
    case GateReason.limitMonthly:
      final date = at == null
          ? ''
          : MaterialLocalizations.of(context).formatShortMonthDay(at);
      return l.gateLimitMonthly(date);
    case GateReason.featureLocked:
      return l.gateFeatureLocked;
  }
}

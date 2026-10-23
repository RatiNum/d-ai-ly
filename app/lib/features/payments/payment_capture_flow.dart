import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/home_refresh.dart';
import '../../shared/app_snack.dart';
import 'data/payment_capture.dart';

/// 앱이 뜨거나 돌아올 때 — 결제 알림 큐를 비워 지출을 적고, 적은 것을 스낵바로 알린다
/// ('결제 알림으로 스타벅스 4,500원을 적었어요' + 되돌리기). 취소로 지운 행만 있으면
/// 조용히 가계부만 새로 읽는다.
///
/// 스낵바 콜백이 돌 때 부른 화면이 이미 바뀌었을 수 있어 메신저·컨테이너를 먼저 잡고
/// 컨테이너로 무효화한다(지출 삭제 되돌리기와 같은 구조). 미지원·꺼짐은 안에서 걸러진다.
Future<void> drainPaymentsInForeground(
  BuildContext context, {
  PaymentCapture? capture,
}) async {
  final service = capture ?? PaymentCapture();
  if (!service.supported) return;
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final result = await service.drain();
  if (result.isEmpty) return;
  _refresh(container, result.months);
  final rows = result.inserted;
  if (rows.isEmpty || messenger == null) return;
  final first = rows.first;
  showAppSnack(
    messenger,
    rows.length == 1
        ? l.paymentCapturedOne(
            first.merchant ?? l.expenseLabel,
            l.amountWon(first.amount),
          )
        : l.paymentCapturedMany(rows.length),
    actionLabel: l.commonUndo,
    onAction: () async {
      await service.undo(rows);
      _refresh(container, result.months);
    },
  );
}

void _refresh(ProviderContainer container, Set<String> months) {
  if (months.isEmpty) {
    invalidateMoneyRelatedIn(container, income: false);
    return;
  }
  for (final month in months) {
    invalidateMoneyRelatedIn(container, month: month, income: false);
  }
}

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gate_denied.dart';
import '../../../core/platform/platform_caps.dart';
import '../../../core/services/ocr_api_service.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/gate_message.dart';
import '../../input/data/function_dispatcher.dart';
import '../../usability/data/usability_probe.dart';
import '../../input/data/input_evidence.dart';
import '../../input/widgets/evidence_sheet.dart';

/// 영수증 읽기 — 사진의 글자(기기 OCR) → /ocr/parse → 지출·수입 저장 → 결과 스낵바.
///
/// 가계부의 스캔 버튼과 다른 앱에서 공유받은 사진이 같은 길을 지난다. [recognize] 는
/// 사진을 골라 글자를 읽는 단계로, 기본은 카메라(데스크톱은 파일 선택)다. 글자가 없으면
/// (고르지 않았거나 비었으면) 아무것도 하지 않는다.
Future<void> scanReceipt(
  BuildContext context,
  WidgetRef ref, {
  Future<String?> Function()? recognize,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context)!; // async 이전에 캡처
  if (!PlatformCaps.receiptOcr) {
    showAppSnack(messenger, l.ocrUnsupported);
    return;
  }
  try {
    final read = recognize ?? () => OcrCaptureService().captureAndRecognize();
    final text = await read();
    if (text == null || text.trim().isEmpty) return;
    final result = await OcrApiService().parseReceipt(text);
    VoidCallback? openEvidence;
    if (result['success'] == true) {
      final funcs = (result['functions_called'] as List?) ?? const [];
      // 실행 규칙(금액 문자열 파싱·0원 가드·무효화 범위·저축 배분)은
      // FunctionDispatcher 단일 소유다 — 여기 복제했던 동안 금액이 문자열로
      // 오면 OCR 만 조용히 버리는 식으로 경로가 갈라져 있었다.
      // 영수증 경로의 불변식 두 가지(함수 집합 제한·오늘 날짜)는 디스패처 옵션으로
      // 건다 — 화면은 호출 목록을 만지지 않는다(architecture_test 규칙).
      final dispatcher = FunctionDispatcher(
        ref,
        alarmDefaultLabel: l.inputAlarmDefaultLabel,
        expenseSource: 'ocr',
        allowedFunctions: const {'add_expense', 'add_income'},
        dateFromToday: true,
      );
      await dispatcher.applyAll(
        funcs.map((f) => Map<String, dynamic>.from(f as Map)),
      );
      UsabilityProbe.saved(
        UsabilityMethod.photo,
        dispatcher.applied.map((r) => r.kind),
      );
      // 근거 보기 — 사진에서 읽은 글자가 원문이다.
      final evidence = buildInputEvidence(
        text: text.trim(),
        origin: EvidenceOrigin.photo,
        calls: dispatcher.batchCalls,
        applied: dispatcher.applied,
        appliedFrom: dispatcher.appliedFrom,
      );
      if (evidence.rows.isNotEmpty) {
        openEvidence = () {
          if (context.mounted) showEvidenceSheet(context, evidence);
        };
      }
    }
    showAppSnack(
      messenger,
      (result['message'] as String?) ?? l.ocrProcessed,
      detailsLabel: openEvidence == null ? null : l.evOpen,
      onDetails: openEvidence,
    );
  } catch (e) {
    // 게이트 거부는 실패가 아니라 안내 — 사유·초기화 시각을 그대로 보여준다.
    final gate = e is DioException ? GateDenied.tryParse(e) : null;
    if (!context.mounted) return;
    if (gate != null) {
      showAppSnack(messenger, gateMessage(context, gate));
    } else if (OcrCaptureService.isLanguagePackMissing(e)) {
      // 고칠 방법이 있는 실패 — '인식 실패' 대신 언어 팩 추가 경로를 알린다.
      showAppSnack(
        messenger,
        l.ocrLanguagePackMissing,
        tone: SnackTone.error,
        duration: const Duration(seconds: 8),
      );
    } else {
      showAppSnack(messenger, l.ocrFailed, tone: SnackTone.error);
    }
  }
}

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gate_denied.dart';
import '../../../core/services/ocr_api_service.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/gate_message.dart';
import '../../input/data/function_dispatcher.dart';
import '../data/schedule_photo.dart';
import 'schedule_preview_sheet.dart';
import '../../usability/data/usability_probe.dart';

/// 일정 사진 → 저장 후보 → 미리보기에서 고른 것만 저장. 시간표 격자는 기기에서
/// 해석하고(매주 반복), 포스터·공지는 텍스트만 서버로 보낸다. 이미지는 보내지 않는다.
///
/// 캘린더의 사진 버튼과 다른 앱에서 공유받은 사진이 같은 길을 지난다. [capture] 는
/// 사진을 골라 글자 상자를 읽는 단계로, 기본은 카메라(데스크톱은 파일 선택)다.
Future<void> scanSchedulePhoto(
  BuildContext context,
  WidgetRef ref, {
  Future<ScheduleCapture?> Function()? capture,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context)!;
  try {
    final read = capture ?? () => OcrCaptureService().captureSchedulePhoto();
    final shot = await read();
    if (shot == null || !context.mounted) return;
    final plan = await planSchedulePhoto(
      boxes: shot.boxes,
      text: shot.text,
      pixels: shot.pixels,
      serverParse: (text) => OcrApiService().parseSchedule(text),
    );
    if (!context.mounted) return;
    if (plan.items.isEmpty) {
      showAppSnack(messenger, plan.message ?? l.photoScheduleNotFound);
      return;
    }
    final picked = await SchedulePreviewSheet.show(context, plan);
    if (picked == null || picked.isEmpty || !context.mounted) return;
    // 매주 반복 수업은 디스패처가 저장 끝에 한 번 펼친다(앱 시작 때만 펼치면 다음
    // 주가 비어 보였다). 같은 시간표를 다시 찍어도 이미 있는 수업은 다시 넣지 않는다.
    final dispatcher = FunctionDispatcher(
      ref,
      alarmDefaultLabel: l.inputAlarmDefaultLabel,
      allowedFunctions: const {'add_calendar'},
      skipExistingSeries: true,
    );
    await dispatcher.applyAll(plan.pick(picked));
    UsabilityProbe.saved(
      UsabilityMethod.photo,
      dispatcher.applied.map((r) => r.kind),
    );
    final saved = dispatcher.applied.length;
    final skipped = dispatcher.skippedExisting;
    showAppSnack(
      messenger,
      skipped == 0
          ? l.photoScheduleSaved(saved)
          : saved == 0
          ? l.photoScheduleAllExisting
          : l.photoScheduleSavedSkipped(saved, skipped),
    );
  } catch (e) {
    debugPrint('schedule photo failed: $e');
    final gate = e is DioException ? GateDenied.tryParse(e) : null;
    if (!context.mounted) return;
    // 한도·권한 안내는 실패가 아니라 정보 — 오류 색은 진짜 실패에만.
    if (gate != null) {
      showAppSnack(messenger, gateMessage(context, gate));
    } else if (OcrCaptureService.isLanguagePackMissing(e)) {
      showAppSnack(
        messenger,
        l.ocrLanguagePackMissing,
        tone: SnackTone.error,
        duration: const Duration(seconds: 8),
      );
    } else {
      showAppSnack(messenger, l.photoScheduleFailed, tone: SnackTone.error);
    }
  }
}

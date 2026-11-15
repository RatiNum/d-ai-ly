import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/ocr_capture_service.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/action_sheet.dart';
import '../calendar/widgets/schedule_photo_scan.dart';
import '../chat/widgets/chat_import.dart';
import '../expenses/widgets/receipt_scan.dart';

/// 공유받은 사진을 무엇으로 읽을까.
enum SharedImageChoice { receipt, schedule, chat, cancel }

/// 공유받은 사진을 읽는 세 길 — 가계부의 영수증 읽기, 캘린더의 일정 사진 읽기, 대화 스크린샷 읽기에 사진
/// 파일을 그대로 넘긴다(카메라·파일 선택 단계만 건너뛴다). 테스트가 가짜로 바꿔 끼운다.
abstract class SharedImageReader {
  Future<void> receipt(BuildContext context, WidgetRef ref, String path);

  Future<void> schedule(BuildContext context, WidgetRef ref, String path);

  Future<void> chat(BuildContext context, WidgetRef ref, String path);
}

class _OcrReader implements SharedImageReader {
  const _OcrReader();

  @override
  Future<void> receipt(BuildContext context, WidgetRef ref, String path) =>
      scanReceipt(
        context,
        ref,
        recognize: () => OcrCaptureService().recognizeFile(path),
      );

  @override
  Future<void> schedule(BuildContext context, WidgetRef ref, String path) =>
      scanSchedulePhoto(
        context,
        ref,
        capture: () => OcrCaptureService().readScheduleFile(path),
      );

  @override
  Future<void> chat(BuildContext context, WidgetRef ref, String path) =>
      importSharedChatImage(context, ref, path);
}

final sharedImageReaderProvider = Provider<SharedImageReader>(
  (ref) => const _OcrReader(),
);

/// 공유받은 사진 — '영수증으로 읽기 / 일정 사진으로 읽기 / 대화 스크린샷으로 읽기 / 취소' 를 묻고 고른 길로 읽는다.
/// [onChoice] 는 읽기 전에 부른다(셸이 그 탭으로 옮겨 결과가 보이게). 앱 캐시에 복사해 둔
/// 사진은 읽고 나면(고르지 않아도) 지운다 — 원본은 보낸 앱의 것이라 건드리지 않는다.
Future<void> readSharedImage(
  BuildContext context,
  WidgetRef ref,
  String path, {
  void Function(SharedImageChoice choice)? onChoice,
}) async {
  try {
    final l = AppLocalizations.of(context)!;
    final choice = await showActionSheet<SharedImageChoice>(context, [
      SheetAction(
        SharedImageChoice.receipt,
        Icons.receipt_long_rounded,
        l.shareImageReceipt,
      ),
      SheetAction(
        SharedImageChoice.schedule,
        Icons.event_note_rounded,
        l.shareImageSchedule,
      ),
      SheetAction(
        SharedImageChoice.chat,
        Icons.forum_outlined,
        l.shareImageChat,
      ),
      SheetAction(
        SharedImageChoice.cancel,
        Icons.close_rounded,
        l.commonCancel,
      ),
    ]);
    if (choice == null ||
        choice == SharedImageChoice.cancel ||
        !context.mounted) {
      return;
    }
    onChoice?.call(choice);
    final reader = ref.read(sharedImageReaderProvider);
    switch (choice) {
      case SharedImageChoice.receipt:
        await reader.receipt(context, ref, path);
      case SharedImageChoice.schedule:
        await reader.schedule(context, ref, path);
      case SharedImageChoice.chat:
        await reader.chat(context, ref, path);
      case SharedImageChoice.cancel:
        break;
    }
  } finally {
    try {
      File(path).deleteSync();
    } catch (_) {
      // 이미 지웠거나 없는 파일 — 무해.
    }
  }
}

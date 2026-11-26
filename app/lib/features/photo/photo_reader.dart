import 'dart:io' show File;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/platform/platform_caps.dart';
import '../../core/services/ocr_box.dart';
import '../../core/services/ocr_capture_service.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/app_snack.dart';
import '../../shared/widgets/action_sheet.dart';
import '../calendar/widgets/schedule_photo_scan.dart';
import '../chat/data/chat_capture.dart';
import '../chat/data/chat_screenshot_parser.dart';
import '../chat/data/chat_transcript.dart';
import '../chat/widgets/chat_import.dart';
import '../expenses/widgets/receipt_scan.dart';

/// 사진 한 장이 무엇인가 — 영수증, 일정(포스터·공지·시간표), 메신저 대화 스크린샷.
enum PhotoKind { receipt, schedule, chat }

// 글자 인식은 음절 사이에 빈칸을 자주 끼운다('결 제', '승 인 번호') — 빈칸을 모두 지운
// 글에서 찾는다.
final _chatChrome = RegExp(
  r'메시지입력|메시지를입력|메시지보내기|답장을보냈|읽음|message',
  caseSensitive: false,
);
// 보낸 시각 '오후 7:08' — 글자 인식이 쌍점을 놓치면 '오후705'·'오후7708' 이 된다. '오후 2시'
// 처럼 시 단위로 적은 일정과는 숫자가 셋 이상 이어지는지로 가른다.
final _chatStamp = RegExp(r'(오전|오후)(\d{1,2}[:;.]\d{2}|\d{3,4})(?!\d)');
final _monthDay = RegExp(r'\d{1,2}월\d{1,2}일');
const _receiptCues = [
  '합계', '총액', '결제', '승인', '사업자', '부가세', '상품명', '수량', '단가', //
  '영수증', '가맹점', '거스름', '받을금액', '카드', '현금', '할인',
];
final _scheduleCue = RegExp(
  r'\d{1,2}월\d{1,2}일|\d{1,2}/\d{1,2}|\d{4}[.\-]\d{1,2}[.\-]\d{1,2}|'
  r'(오전|오후)\d{1,2}(시|:)|\d{1,2}시|[(（][월화수목금토일][)）]',
);

/// OCR 로 읽은 글자로 사진 종류를 가늠한다. 모르겠으면 null(부른 쪽이 탭으로 정하거나 묻는다).
///
/// 순서가 중요하다: 대화 스크린샷에도 '카드로 결제했어' 같은 말이 들어가므로 메신저 틀
/// (입력칸·읽음 표시)이나 보낸 시각('오후 7:08' 셋 이상, 날짜가 없으면 둘)을 먼저 보고,
/// 영수증은 영수증 낱말이 둘 이상일 때만, 일정은 날짜·시각이 있거나 요일 머리줄이 있으면
/// 고른다. 그래도 모르면 기기 OCR 의 줄 상자 좌우 배치([boxes])로 양쪽이 주고받은 말이
/// 넷 이상이면 대화로 본다 — 시간표의 칸도 좌우로 놓여 이 신호는 맨 뒤에 둔다(웹 OCR 은
/// 쪽 전체를 한 덩어리로 읽어 이 신호가 없다).
/// 실제 사진 13장(영수증 3·포스터 2·시간표 1·대화 7)의 웹 OCR 결과로 맞췄다
/// (docs/experiments/photo/kind_tesseract_2026-11-26.json, test/photo_kind_test.dart).
PhotoKind? guessPhotoKind(
  String text, {
  List<OcrBox> boxes = const [],
  double? width,
  double? height,
}) {
  final flat = text.replaceAll(RegExp(r'\s+'), '');
  final stamps = _chatStamp.allMatches(flat).length;
  if (_chatChrome.hasMatch(flat) ||
      stamps >= 3 ||
      (stamps >= 2 && !_monthDay.hasMatch(flat))) {
    return PhotoKind.chat;
  }
  final receipt = _receiptCues.where(flat.contains).length;
  if (receipt >= 2) return PhotoKind.receipt;
  if (_scheduleCue.hasMatch(flat)) return PhotoKind.schedule;
  // 시간표 머리줄 — 낱글자로 떨어진 요일이 셋 이상('월 화 수 목 금').
  final weekdays = {
    for (final w in text.split(RegExp(r'\s+')))
      if (w.length == 1 && '월화수목금토일'.contains(w)) w,
  };
  if (weekdays.length >= 3) return PhotoKind.schedule;
  if (boxes.isNotEmpty) {
    final t = parseChatScreenshot(boxes, width: width, height: height);
    final mine = t.messages.where((m) => m.speaker == ChatSpeaker.me).length;
    final others = t.messages.length - mine;
    if (t.messages.length >= 4 && mine >= 1 && others >= 1) {
      return PhotoKind.chat;
    }
  }
  return null;
}

/// 사진 읽기의 바깥 부분 — 테스트가 OCR·각 읽기 길을 가짜로 바꿔 끼운다.
abstract class PhotoPorts {
  /// 처음 한 번 읽기(종류 가늠용, 일정이면 그대로 쓴다).
  Future<ScheduleCapture> read(String path);

  Future<void> receipt(BuildContext context, WidgetRef ref, String path);

  Future<void> schedule(
    BuildContext context,
    WidgetRef ref,
    ScheduleCapture shot,
  );

  Future<void> chat(BuildContext context, WidgetRef ref, String path);

  Future<void> chatText(BuildContext context, WidgetRef ref, String text);
}

class _RealPhotoPorts implements PhotoPorts {
  const _RealPhotoPorts();

  @override
  Future<ScheduleCapture> read(String path) =>
      OcrCaptureService().readScheduleFile(path);

  // 영수증은 글을 한 덩어리로 읽는 쪽이 낫다(웹은 영수증용 흑백 처리) — 한 번 더 읽는다.
  @override
  Future<void> receipt(BuildContext context, WidgetRef ref, String path) =>
      scanReceipt(
        context,
        ref,
        recognize: () => OcrCaptureService().recognizeFile(path),
      );

  @override
  Future<void> schedule(
    BuildContext context,
    WidgetRef ref,
    ScheduleCapture shot,
  ) => scanSchedulePhoto(context, ref, capture: () async => shot);

  // 대화는 말풍선 바탕을 지우는 대화용 처리로 다시 읽는다(웹). 기기 OCR 은 같다.
  @override
  Future<void> chat(BuildContext context, WidgetRef ref, String path) =>
      importChatScreenshots(context, ref, paths: [path]);

  @override
  Future<void> chatText(BuildContext context, WidgetRef ref, String text) =>
      importChatText(context, ref, text);
}

final photoPortsProvider = Provider<PhotoPorts>(
  (ref) => const _RealPhotoPorts(),
);

/// 사진을 어디서 가져올까.
enum PhotoSource { camera, gallery, file, captureRegion, clipboardImage }

/// 사진 고르기 — 휴대폰은 카메라·앨범, 맥은 파일·화면에서 잡기·복사한 캡처, 웹·Windows 는
/// 파일 하나(사진이나 카카오톡 대화 내보내기 txt·csv). 고른 것이 없으면 null.
typedef PickedPhoto = ({String path, String name, bool temporary});

const _chatFileExts = {'txt', 'csv'};
const _imageExts = {'jpg', 'jpeg', 'png', 'heic', 'heif', 'webp', 'bmp', 'gif'};

/// 입력바의 사진 버튼 — 어느 탭에서든 한 버튼으로 영수증·일정 사진·대화 스크린샷을 읽는다
/// (2026-11-26, 탭마다 따로 있던 영수증 스캔·일정 사진·대화 스크린샷 입구를 하나로).
///
/// 사진을 한 번 읽어 [guessPhotoKind] 로 종류를 정하고 그 길로 보낸다. 가늠하지 못하면
/// 지금 탭으로 정하고(가계부 → 영수증, 캘린더 → 일정), 그래도 모르면 묻는다. 카카오톡
/// '대화 내보내기' 파일을 고르면 대화 글로 읽는다.
Future<void> readPhoto(
  BuildContext context,
  WidgetRef ref, {
  required String tab,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (!PlatformCaps.receiptOcr) {
    showAppSnack(messenger, l.ocrUnsupported);
    return;
  }
  final source = await _pickSource(context);
  if (source == null || !context.mounted) return;
  PickedPhoto? picked;
  try {
    picked = await _pick(source);
  } catch (e) {
    debugPrint('photo pick failed: $e');
    showAppSnack(
      messenger,
      ChatCapture.isPermissionError(e)
          ? l.chatCapturePermission
          : l.photoReadFailed,
      tone: SnackTone.error,
      duration: const Duration(seconds: 8),
    );
    return;
  }
  if (picked == null) {
    if (source == PhotoSource.clipboardImage) {
      showAppSnack(messenger, l.chatNoClipboardImage);
    }
    return;
  }
  if (!context.mounted) return;
  try {
    await readPhotoFile(context, ref, picked.path, name: picked.name, tab: tab);
  } finally {
    if (picked.temporary) {
      try {
        File(picked.path).deleteSync();
      } catch (_) {}
    }
  }
}

/// 이미 있는 사진(또는 대화 파일) 한 장을 읽어 종류에 맞는 길로 보낸다. 파일은 부른 쪽이 지운다.
Future<void> readPhotoFile(
  BuildContext context,
  WidgetRef ref,
  String path, {
  required String tab,
  String? name,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final ports = ref.read(photoPortsProvider);
  final ext = _ext(name ?? path);
  if (_chatFileExts.contains(ext)) {
    final text = decodeChatFile(await XFile(path).readAsBytes());
    if (!context.mounted) return;
    if (text.trim().isEmpty) {
      showAppSnack(messenger, l.chatFileUnreadable);
      return;
    }
    await ports.chatText(context, ref, text);
    return;
  }
  ScheduleCapture shot;
  // 웹의 글자 인식은 몇 초 걸린다 — 읽는 동안 알린다(결과가 나오면 바로 내린다).
  showAppSnack(messenger, l.photoReading, duration: const Duration(minutes: 1));
  try {
    shot = await ports.read(path);
  } catch (e) {
    debugPrint('photo read failed: $e');
    messenger.hideCurrentSnackBar();
    showAppSnack(
      messenger,
      OcrCaptureService.isLanguagePackMissing(e)
          ? l.ocrLanguagePackMissing
          : l.photoReadFailed,
      tone: SnackTone.error,
    );
    return;
  }
  messenger.hideCurrentSnackBar();
  if (!context.mounted) return;
  if (shot.text.trim().isEmpty && shot.boxes.isEmpty) {
    showAppSnack(messenger, l.photoNoText);
    return;
  }
  final kind =
      guessPhotoKind(
        shot.text,
        boxes: shot.boxes,
        width: shot.pixels?.width.toDouble(),
        height: shot.pixels?.height.toDouble(),
      ) ??
      _kindForTab(tab) ??
      await _askKind(context);
  if (kind == null || !context.mounted) return;
  switch (kind) {
    case PhotoKind.receipt:
      await ports.receipt(context, ref, path);
    case PhotoKind.schedule:
      await ports.schedule(context, ref, shot);
    case PhotoKind.chat:
      await ports.chat(context, ref, path);
  }
}

PhotoKind? _kindForTab(String tab) => switch (tab) {
  'expenses' => PhotoKind.receipt,
  'calendar' => PhotoKind.schedule,
  _ => null,
};

Future<PhotoKind?> _askKind(BuildContext context) {
  final l = AppLocalizations.of(context)!;
  return showActionSheet<PhotoKind>(context, [
    SheetAction(
      PhotoKind.receipt,
      Icons.receipt_long_rounded,
      l.shareImageReceipt,
    ),
    SheetAction(
      PhotoKind.schedule,
      Icons.event_note_rounded,
      l.shareImageSchedule,
    ),
    SheetAction(PhotoKind.chat, Icons.forum_outlined, l.shareImageChat),
  ]);
}

String _ext(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// 고를 길이 하나뿐이면(웹·Windows: 파일) 묻지 않는다.
Future<PhotoSource?> _pickSource(BuildContext context) async {
  final l = AppLocalizations.of(context)!;
  final options = <SheetAction<PhotoSource>>[
    if (PlatformCaps.ocrUsesCamera) ...[
      SheetAction(PhotoSource.camera, Icons.photo_camera_outlined, l.photoTake),
      SheetAction(
        PhotoSource.gallery,
        Icons.photo_library_outlined,
        l.photoAlbum,
      ),
    ] else
      SheetAction(PhotoSource.file, Icons.folder_open_rounded, l.photoFile),
    if (PlatformCaps.chatScreenCapture) ...[
      SheetAction(
        PhotoSource.captureRegion,
        Icons.crop_free_rounded,
        l.chatCaptureRegion,
      ),
      SheetAction(
        PhotoSource.clipboardImage,
        Icons.content_paste_rounded,
        l.photoPasteCapture,
      ),
    ],
  ];
  if (options.length == 1) return options.single.value;
  return showActionSheet<PhotoSource>(context, options);
}

Future<PickedPhoto?> _pick(PhotoSource source) async {
  switch (source) {
    case PhotoSource.camera:
    case PhotoSource.gallery:
      final x = await ImagePicker().pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
      );
      if (x == null) return null;
      return (
        path: x.path,
        name: x.name,
        temporary: source == PhotoSource.camera,
      );
    case PhotoSource.file:
      final f = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            label: 'images',
            extensions: _imageExts.toList(),
            uniformTypeIdentifiers: const ['public.image'],
            mimeTypes: const ['image/*'],
          ),
          XTypeGroup(
            label: 'chat',
            extensions: _chatFileExts.toList(),
            uniformTypeIdentifiers: const [
              'public.plain-text',
              'public.comma-separated-values-text',
            ],
            mimeTypes: const ['text/plain', 'text/csv'],
          ),
        ],
      );
      if (f == null) return null;
      return (path: f.path, name: f.name, temporary: false);
    case PhotoSource.captureRegion:
    case PhotoSource.clipboardImage:
      const cap = ChatCapture();
      final p = source == PhotoSource.captureRegion
          ? await cap.captureRegion()
          : await cap.clipboardImage();
      if (p == null) return null;
      return (path: p, name: p, temporary: true);
  }
}

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/gate_denied.dart';
import '../../../core/platform/platform_caps.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/gate_message.dart';
import '../../../shared/keep_all.dart';
import '../../input/data/function_dispatcher.dart';
import '../data/chat_api_service.dart';
import '../data/chat_plan.dart';
import '../data/chat_prefs.dart';
import '../data/chat_screenshot_parser.dart';
import '../data/chat_text_parser.dart';
import '../data/chat_transcript.dart';
import 'chat_preview_sheet.dart';

/// 대화 읽기의 바깥 부분 — 테스트가 OCR·서버·저장을 가짜로 바꿔 끼운다.
abstract class ChatImportPorts {
  /// 스크린샷들을 고른다(모바일은 사진 보관함, 데스크톱은 파일 선택). 없으면 빈 목록.
  Future<List<String>> pickScreenshots();

  /// 사진 한 장 → 글자 상자로 복원한 대화.
  Future<ChatTranscript> readScreenshot(String path);

  Future<Map<String, dynamic>> parse(ChatTranscript t);
}

class _RealPorts implements ChatImportPorts {
  const _RealPorts();

  @override
  Future<List<String>> pickScreenshots() async => [
    for (final x in await ImagePicker().pickMultiImage()) x.path,
  ];

  @override
  Future<ChatTranscript> readScreenshot(String path) async {
    final shot = await OcrCaptureService().readScheduleFile(path);
    return parseChatScreenshot(
      shot.boxes,
      width: shot.pixels?.width.toDouble(),
      height: shot.pixels?.height.toDouble(),
    );
  }

  @override
  Future<Map<String, dynamic>> parse(ChatTranscript t) =>
      ChatApiService().parse(t);
}

final chatImportPortsProvider = Provider<ChatImportPorts>(
  (ref) => const _RealPorts(),
);

/// 홈의 '대화에서 기록 찾기' — 대화를 붙여 넣거나 스크린샷을 고르는 시트. 클립보드에
/// 대화가 있으면 미리 채운다.
Future<void> openChatImport(BuildContext context, WidgetRef ref) async {
  String initial = '';
  try {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (looksLikeChat(clip)) initial = clip;
  } catch (_) {}
  if (!context.mounted) return;
  final choice = await showModalBottomSheet<({String? text, bool pick})>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ChatInputSheet(initial: initial),
  );
  if (choice == null || !context.mounted) return;
  if (choice.pick) {
    await importChatScreenshots(context, ref);
  } else if (choice.text != null && choice.text!.trim().isNotEmpty) {
    await importChatText(context, ref, choice.text!);
  }
}

class _ChatInputSheet extends StatefulWidget {
  const _ChatInputSheet({required this.initial});
  final String initial;

  @override
  State<_ChatInputSheet> createState() => _ChatInputSheetState();
}

class _ChatInputSheetState extends State<_ChatInputSheet> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.chatImportTitle, style: text.titleMedium),
            const SizedBox(height: 4),
            Text(keepAll(l.chatImportHint), style: text.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                labelText: l.chatPasteLabel,
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (PlatformCaps.receiptOcr)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l.chatPickScreenshots),
                    onPressed: () =>
                        Navigator.of(context).pop((text: null, pick: true)),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _ctrl.text.trim().isEmpty
                      ? null
                      : () => Navigator.of(
                          context,
                        ).pop((text: _ctrl.text, pick: false)),
                  child: Text(l.chatFind),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 붙여 넣은(또는 공유받은·복사한) 대화 → 찾기.
Future<void> importChatText(
  BuildContext context,
  WidgetRef ref,
  String raw,
) async {
  final mine = await const ChatPrefs().myNames();
  if (!context.mounted) return;
  await _run(context, ref, () async => parseChatText(raw, myNames: mine));
}

/// 대화 스크린샷(여러 장 가능) → 찾기. [paths] 가 없으면 고르게 한다. 공유받아 앱 캐시에
/// 복사한 사진은 부른 쪽이 지운다.
Future<void> importChatScreenshots(
  BuildContext context,
  WidgetRef ref, {
  List<String>? paths,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context)!;
  if (!PlatformCaps.receiptOcr) {
    showAppSnack(messenger, l.ocrUnsupported);
    return;
  }
  final ports = ref.read(chatImportPortsProvider);
  final picked = paths ?? await ports.pickScreenshots();
  if (picked.isEmpty || !context.mounted) return;
  await _run(context, ref, () async {
    final shots = [for (final p in picked) await ports.readScreenshot(p)];
    return mergeScreenshots(shots);
  });
}

Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  Future<ChatTranscript> Function() read,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context)!;
  try {
    var t = await read();
    if (!context.mounted) return;
    if (t.isEmpty) {
      showAppSnack(messenger, l.chatEmpty);
      return;
    }
    if (t.needsMe) {
      final me = await pickChatMe(context, t.names);
      if (me == null || !context.mounted) return;
      t = t.withMe(me.isEmpty ? null : me);
      if (me.isNotEmpty) await const ChatPrefs().rememberMe(me);
    }
    final ports = ref.read(chatImportPortsProvider);
    final response = await ports.parse(t);
    if (!context.mounted) return;
    if (response['success'] != true) {
      showAppSnack(
        messenger,
        (response['message'] as String?) ?? l.chatReadFailed,
        tone: SnackTone.error,
      );
      return;
    }
    final today = todayYmd();
    final first = planFromChat(response, t, baseDay: today);
    if (first.items.isEmpty) {
      showAppSnack(messenger, l.chatNothing);
      return;
    }
    final calls = await ChatPreviewSheet.show(
      context,
      transcript: t,
      baseDay: today,
      replan: (day) => planFromChat(response, t, baseDay: day),
    );
    if (calls == null || calls.isEmpty || !context.mounted) return;
    final dispatcher = FunctionDispatcher(
      ref,
      alarmDefaultLabel: l.inputAlarmDefaultLabel,
      allowedFunctions: const {'add_calendar', 'add_expense', 'add_income'},
      expenseSource: 'chat',
    );
    await dispatcher.applyAll(calls);
    showAppSnack(messenger, l.chatSaved(dispatcher.applied.length));
  } catch (e) {
    debugPrint('chat import failed: $e');
    final gate = e is DioException ? GateDenied.tryParse(e) : null;
    if (!context.mounted) return;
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
      showAppSnack(messenger, l.chatReadFailed, tone: SnackTone.error);
    }
  }
}

/// 공유받은 사진 한 장을 대화 스크린샷으로 — 다 읽으면 캐시 사본을 지우는 일은
/// [readSharedImage] 가 한다.
Future<void> importSharedChatImage(
  BuildContext context,
  WidgetRef ref,
  String path,
) => importChatScreenshots(context, ref, paths: [path]);

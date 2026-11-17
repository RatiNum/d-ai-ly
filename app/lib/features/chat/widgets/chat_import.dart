import 'dart:convert' show utf8;
import 'dart:io' show File;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:dio/dio.dart' show DioException;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show
        Clipboard,
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        LogicalKeyboardKey;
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
import '../../../providers/calendar_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../input/data/function_dispatcher.dart';
import '../data/chat_api_service.dart';
import '../data/chat_capture.dart';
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

/// 이미 저장된 기록과 겹치는 후보 — 후보의 날짜에 있는 일정과 그 달의 지출·수입을 읽어
/// [existingItems] 로 맞춘다. 테스트가 바꿔 끼운다.
final chatExistingLookupProvider =
    Provider<Future<Set<int>> Function(ChatPlan plan)>((ref) {
      return (plan) async {
        final cal = ref.read(calendarRepositoryProvider);
        final money = ref.read(expensesRepositoryProvider);
        final events = <Map<String, dynamic>>[];
        for (final d in {
          for (final e in plan.items)
            if (e.kind == ChatItemKind.event) e.date,
        }) {
          events.addAll(await cal.getEventsByDate(d));
        }
        final expenses = <Map<String, dynamic>>[];
        final incomes = <Map<String, dynamic>>[];
        for (final m in {
          for (final e in plan.items)
            if (e.kind != ChatItemKind.event) e.date.substring(0, 7),
        }) {
          expenses.addAll(await money.getExpensesByMonth(m));
          incomes.addAll(await money.getIncomesByMonth(m));
        }
        return existingItems(
          plan,
          events: events,
          expenses: expenses,
          incomes: incomes,
        );
      };
    });

final chatImportPortsProvider = Provider<ChatImportPorts>(
  (ref) => const _RealPorts(),
);

/// 대화 입력 시트가 돌려주는 것.
sealed class ChatInput {
  const ChatInput();
}

/// 붙여 넣었거나 파일에서 읽은 대화 글.
class ChatInputText extends ChatInput {
  const ChatInputText(this.text);
  final String text;
}

/// 끌어다 놓은 스크린샷들(원본이라 지우지 않는다).
class ChatInputImages extends ChatInput {
  const ChatInputImages(this.paths);
  final List<String> paths;
}

/// 시트를 닫은 뒤 할 일 — 사진 고르기, 화면에서 잡기, 클립보드의 캡처.
enum ChatInputAction { pick, captureRegion, clipboardImage }

class ChatInputDo extends ChatInput {
  const ChatInputDo(this.action);
  final ChatInputAction action;
}

const _textExts = {'txt', 'csv'};
const _imageExts = {'png', 'jpg', 'jpeg', 'heic', 'tif', 'tiff', 'webp', 'gif'};

String _ext(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// 끌어다 놓은 파일들 중 읽을 것 — 대화 파일이 있으면 그 첫 파일, 없으면 이미지들.
({String? chatFile, List<String> images}) sortDropped(List<String> paths) {
  final text = paths.where((p) => _textExts.contains(_ext(p)));
  return (
    chatFile: text.isEmpty ? null : text.first,
    images: [
      if (text.isEmpty)
        for (final p in paths)
          if (_imageExts.contains(_ext(p))) p,
    ],
  );
}

/// 대화 파일(카카오톡 '대화 내보내기' txt·csv)의 글. BOM 이 있어도, 깨진 바이트가 있어도
/// 읽는다(깨진 글자는 대화 복원에서 걸러진다).
String decodeChatFile(List<int> bytes) =>
    utf8.decode(bytes, allowMalformed: true).replaceFirst('﻿', '');

/// 홈의 '대화에서 기록 찾기' — 대화를 붙여 넣거나, 스크린샷을 고르거나(데스크톱은 창에
/// 끌어다 놓기도), 화면에서 잡거나, 카카오톡 대화 내보내기 파일을 연다. 클립보드에 대화가
/// 있으면 미리 채운다. macOS 에서 캡처를 복사해 두었으면 ⌘V 로 바로 읽는다.
Future<void> openChatImport(BuildContext context, WidgetRef ref) async {
  String initial = '';
  try {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (looksLikeChat(clip)) initial = clip;
  } catch (_) {}
  if (!context.mounted) return;
  final choice = await showModalBottomSheet<ChatInput>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ChatInputSheet(initial: initial),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case ChatInputText(:final text) when text.trim().isNotEmpty:
      await importChatText(context, ref, text);
    case ChatInputText():
      break;
    case ChatInputImages(:final paths):
      await importChatScreenshots(context, ref, paths: paths);
    case ChatInputDo(action: ChatInputAction.pick):
      await importChatScreenshots(context, ref);
    case ChatInputDo(:final action):
      await _importCaptured(context, ref, action);
  }
}

/// 화면에서 잡거나 클립보드의 캡처를 꺼내 읽고, 임시 PNG 는 지운다.
Future<void> _importCaptured(
  BuildContext context,
  WidgetRef ref,
  ChatInputAction action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context)!;
  String? path;
  try {
    const cap = ChatCapture();
    path = action == ChatInputAction.captureRegion
        ? await cap.captureRegion()
        : await cap.clipboardImage();
  } catch (e) {
    debugPrint('chat capture failed: $e');
    showAppSnack(
      messenger,
      ChatCapture.isPermissionError(e)
          ? l.chatCapturePermission
          : l.chatReadFailed,
      tone: SnackTone.error,
      duration: const Duration(seconds: 8),
    );
    return;
  }
  if (path == null) {
    // 영역 잡기를 Esc 로 그만둔 것은 알릴 일이 아니다.
    if (action == ChatInputAction.clipboardImage) {
      showAppSnack(messenger, l.chatNoClipboardImage);
    }
    return;
  }
  if (!context.mounted) return;
  try {
    await importChatScreenshots(context, ref, paths: [path]);
  } finally {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}

@visibleForTesting
class ChatInputSheet extends StatefulWidget {
  const ChatInputSheet({super.key, required this.initial});
  final String initial;

  @override
  State<ChatInputSheet> createState() => _ChatInputSheetState();
}

class _ChatInputSheetState extends State<ChatInputSheet> {
  late final _ctrl = TextEditingController(text: widget.initial);
  bool _dragging = false;
  String? _error;

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _ctrl.dispose();
    super.dispose();
  }

  void _done(ChatInput v) => Navigator.of(context).pop(v);

  Future<void> _openFile() async {
    final l = AppLocalizations.of(context)!;
    final f = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: l.chatOpenFile,
          extensions: _textExts.toList(),
          uniformTypeIdentifiers: const [
            'public.plain-text',
            'public.comma-separated-values-text',
          ],
        ),
      ],
    );
    if (f == null || !mounted) return;
    await _readTextFile(() => f.readAsBytes());
  }

  Future<void> _readTextFile(Future<List<int>> Function() bytes) async {
    final l = AppLocalizations.of(context)!;
    try {
      final text = decodeChatFile(await bytes());
      if (!mounted) return;
      if (text.trim().isEmpty) {
        setState(() => _error = l.chatFileUnreadable);
        return;
      }
      _done(ChatInputText(text));
    } catch (e) {
      debugPrint('chat file unreadable: $e');
      if (mounted) setState(() => _error = l.chatFileUnreadable);
    }
  }

  Future<void> _dropped(List<String> paths) async {
    final l = AppLocalizations.of(context)!;
    final d = sortDropped(paths);
    if (d.chatFile != null) {
      await _readTextFile(() => File(d.chatFile!).readAsBytes());
    } else if (d.images.isNotEmpty) {
      _done(ChatInputImages(d.images));
    } else {
      setState(() => _error = l.chatFileUnreadable);
    }
  }

  @override
  void initState() {
    super.initState();
    if (PlatformCaps.chatScreenCapture) {
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  /// ⌘V — 클립보드에 글이 없으면(⌘⇧⌃4 로 캡처만 복사했으면) 캡처를 읽는다. 글이 있으면
  /// 입력칸이 평소대로 붙여 넣는다. 키는 삼키지 않는다(입력칸의 붙여넣기를 막지 않게).
  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent &&
        e.logicalKey == LogicalKeyboardKey.keyV &&
        HardwareKeyboard.instance.isMetaPressed) {
      Clipboard.hasStrings().then((hasText) {
        if (!hasText && mounted) {
          _done(const ChatInputDo(ChatInputAction.clipboardImage));
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final sheet = SafeArea(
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
            if (PlatformCaps.fileDrop) ...[
              const SizedBox(height: 4),
              Text(
                keepAll(
                  PlatformCaps.chatScreenCapture
                      ? l.chatDropHintMac
                      : l.chatDropHint,
                ),
                style: text.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _dragging ? scheme.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              child: TextField(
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
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  keepAll(_error!),
                  style: text.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (PlatformCaps.receiptOcr)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l.chatPickScreenshots),
                    onPressed: () =>
                        _done(const ChatInputDo(ChatInputAction.pick)),
                  ),
                if (PlatformCaps.chatScreenCapture) ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.screenshot_monitor_outlined),
                    label: Text(l.chatCaptureRegion),
                    onPressed: () =>
                        _done(const ChatInputDo(ChatInputAction.captureRegion)),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.content_paste_go_outlined),
                    label: Text(l.chatPasteCapture),
                    onPressed: () => _done(
                      const ChatInputDo(ChatInputAction.clipboardImage),
                    ),
                  ),
                ],
                OutlinedButton.icon(
                  icon: const Icon(Icons.description_outlined),
                  label: Text(l.chatOpenFile),
                  onPressed: _openFile,
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _ctrl.text.trim().isEmpty
                  ? null
                  : () => _done(ChatInputText(_ctrl.text)),
              child: Text(l.chatFind),
            ),
          ],
        ),
      ),
    );
    if (!PlatformCaps.fileDrop) return sheet;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (d) {
        setState(() => _dragging = false);
        _dropped([for (final f in d.files) f.path]);
      },
      child: sheet,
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
    // 대화방 전체를 내보낸 파일처럼 길면 최근 대화만 읽는다(서버가 한 번에 읽는 양).
    var t = (await read()).recent();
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
      findExisting: ref.read(chatExistingLookupProvider),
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

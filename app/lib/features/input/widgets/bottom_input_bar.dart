import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/verification_note.dart';
import '../../../core/launch/app_actions.dart';
import '../../../core/services/prewarm_service.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/platform/platform_caps.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/services/expense_category.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/input_provider.dart';
import '../../../providers/today_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/gate_message.dart';
import '../../../shared/korean_josa.dart';
import '../../goals/widgets/task_confirm_sheet.dart';
import '../../insights/patterns/event_duration.dart';
import '../../chat/widgets/chat_import.dart';
import '../../photo/photo_reader.dart';
import '../../suggestions/clipboard_offer.dart';
import '../../suggestions/data/favorites.dart';
import '../../suggestions/data/time_patterns.dart';
import '../../suggestions/favorite_offers.dart';
import '../../suggestions/suggestion_actions.dart';
import '../../suggestions/suggestion_providers.dart';
import '../data/applied_record.dart';
import '../data/clarification.dart';
import '../data/evidence_log.dart';
import '../data/function_dispatcher.dart';
import '../data/input_evidence.dart';
import '../data/record_change.dart' show forgetLastInput, rememberLastInput;
import '../data/input_result_summary.dart';
import '../data/input_suggestions.dart';
import '../data/input_submission_controller.dart';
import '../data/user_notes.dart';
import '../data/input_undo.dart';
import '../data/record_correction.dart';
import '../voice/voice_input.dart';
import '../../onboarding/coach/coach_tour.dart';
import '../voice/voice_mic_button.dart';
import 'ampm_correction_snack.dart';
import 'evidence_sheet.dart';
import 'input_assist_row.dart';
import 'target_choice_sheet.dart';
import '../../quick/quick_entry.dart';
import '../../usability/data/usability_probe.dart';
import '../../goals/data/coach_models.dart';
import '../../goals/widgets/plan_conditions.dart';

/// 고치기 칩 줄이 떠 있는 시간. 오전/오후 정정 스낵바와 같다 — 칩 줄이 먼저 내려가면
/// 입력바가 낮아지며 스낵바가 따라 내려가, 누르려던 [오전으로]·[오후로] 자리가 밀린다
/// (11-17 리허설 D: 8초에 칩이 내려가 스낵바가 22pt 내려앉았다).
const quickFixShown = ampmCorrectionShown;

/// 모든 탭 하단 고정 자연어 입력바.
///
/// 제출 흐름(온라인 ↔ 온디바이스 강등·초안 경합·상호작용 로깅)은
/// [InputSubmissionController] 가 소유한다. 이 위젯이 가진 것은 UI 뿐이다 —
/// 입력창·애니메이션·초안 스트립·스낵바, 그리고 결과(SubmitOutcome)→문구 매핑.
/// 바깥 테두리(1.4) 안쪽 모서리 — 바깥과 같은 중심으로 맞춘다.
const double _innerRadius = AppRadius.xl - 1.4;

/// 입력 줄의 좌우 여백 — 끝 버튼(48 안의 40)의 눈에 보이는 간격이 위아래(4 + 4)와 같다.
const double _sidePad = 4;

/// 칩 줄·초안 줄의 좌우 여백(입력 줄을 넓히기 전 값).
const double _rowInset = 16;

class BottomInputBar extends ConsumerStatefulWidget {
  const BottomInputBar({
    super.key,
    this.contextTab = 'home',
    this.coachTargets,
  });

  final String contextTab;

  /// 화면 짚어 주기가 밝힐 자리(입력바 전체·+·사진·마이크). 셸이 건넨다.
  final CoachTargets? coachTargets;

  @override
  ConsumerState<BottomInputBar> createState() => _BottomInputBarState();
}

class _BottomInputBarState extends ConsumerState<BottomInputBar>
    with SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  late final FocusNode _focusNode = FocusNode(onKeyEvent: _onFieldKey);
  bool _isLoading = false;

  /// 입력바 전체(입력창 + 위의 칩)의 포커스. 칩으로 포커스가 옮겨 가도 '입력 중'이다.
  final FocusNode _barFocus = FocusNode(
    debugLabel: 'inputBar',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// 입력창 위 줄(즐겨찾기 묻기·칩 줄)의 첫 칸 — 빈 입력창에서 ↑ 로 옮겨 간다.
  final FocusNode _firstChipFocus = FocusNode(debugLabel: 'firstSuggestion');

  /// Esc 로 닫은 이어 쓰기 제안의 글자. 입력창이 이 글자 그대로인 동안은 다시 띄우지 않는다.
  String? _dismissedFor;

  /// 방금 저장한 것의 고치기 칩(날짜·분류). 잠깐 떠 있다가 내려간다.
  QuickFix? _fix;
  Timer? _fixTimer;

  /// 서버가 되물어 답을 기다리는 원문. 답(칩·직접 친 말)이 오면 합쳐서 다시 보낸다.
  PendingClarification? _pending;
  Timer? _pendingExpiry;

  // 로딩 중 스파클 아이콘 펄스용(왕복 반복). 평상시에는 정지 상태.
  late final AnimationController _sparkleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// 화면에 떠 있는 초안(확정 전). DB 에는 절대 쓰지 않는다.
  List<Map<String, dynamic>>? _draft;

  /// 칩으로 바로 저장하는 중(시간대 제안·간편 입력 즐겨찾기)이거나 방금 저장했다 — 두 번
  /// 누름(더블 클릭)으로 두 번 저장하지 않게. 저장은 금방 끝나 진행 중 표시만으로는 못 막는다.
  bool _savingDirect = false;
  DateTime? _savedDirectAt;
  static const _directGap = Duration(milliseconds: 600);

  /// 음성 입력 세션(듣는 중이면 null 이 아니다). 부분 결과는 입력창의 힌트 자리에 회색으로
  /// 보이고, 최종 결과가 오면 입력창을 채워 평소 경로로 보낸다.
  StreamSubscription<VoiceTranscript>? _voice;
  String _voicePartial = '';

  /// 음성 관문 — 처음 마이크를 누를 때 읽어 둔다(dispose 에서는 ref 를 쓸 수 없다).
  VoiceInput? _voiceInput;

  /// 듣는 중에 다시 눌러 멈췄다 — 뒤에 오는 결과는 입력창에 넣기만 하고 보내지 않는다.
  bool _voiceStopped = false;

  /// 앱 밖(알림 답장 등)에서 온 문장을 차례로 보내는 줄.
  Future<void> _external = Future.value();

  @override
  void initState() {
    super.initState();
    // 알림 답장 같은 바깥 문장은 칩과 같은 평소 경로로 보낸다. 첫 프레임 뒤에 받는다
    // (앱이 알림으로 켜져 문장이 먼저 와 있어도 빌드 중에 보내지 않게).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppActionBus.instance.addHandler(_onAppAction);
    });
    // 포커스 = 곧 제출할 신호 → 백엔드 프리웜(콜드 웨이크업 비용 선지불). 복사해 둔
    // 문장도 이때 한 번 본다(앞에 있을 때만 읽는다).
    // 같은 리스너에서 setState 로 포커스 그라데이션 보더도 토글한다.
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        PrewarmService.ping();
        unawaited(ref.read(clipboardOfferProvider.notifier).check());
      }
      if (mounted) setState(() {});
    });
    // 이어 쓰기 제안은 친 글자에 따라 바뀐다. 새 문장을 치기 시작하면 앞 저장의 고치기
    // 칩은 내려놓는다.
    _controller.addListener(() {
      if (!mounted) return;
      if (_fix != null && _controller.text.trim().isNotEmpty) {
        _setFix(null);
      } else {
        setState(() {});
      }
    });
  }

  /// 바깥 문장 — 잇달아 오면 앞의 것이 끝난 뒤 보낸다(결과 스낵바·되돌리기 그대로).
  bool _onAppAction(AppAction action) {
    if (action is! SubmitText) return false;
    _external = _external.then((_) async {
      if (mounted) await _submit(action.text, fromField: false);
    });
    return true;
  }

  @override
  void dispose() {
    AppActionBus.instance.removeHandler(_onAppAction);
    if (_voice != null) {
      _voice!.cancel();
      unawaited(_voiceInput!.cancel());
    }
    _pendingExpiry?.cancel();
    _fixTimer?.cancel();
    _sparkleCtrl.dispose();
    _firstChipFocus.dispose();
    _barFocus.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// 입력창의 문장을 보낸다. 되묻기에 답하는 중이고 친 말이 답처럼 보이면 원문과
  /// 합친 문장을, 아니면 친 말 그대로(새 문장 — 되묻기는 내려놓는다)를 보낸다.
  Future<void> _onSubmit() async {
    if (_isLoading) return; // IME send 연타로 인한 중복 제출 방지
    final typed = _controller.text.trim();
    if (typed.isEmpty) return;
    // 대화를 붙여 넣었다 — 문장 해석이 아니라 대화 읽기로 보낸다(예전엔 홈 메뉴의 '대화에서
    // 기록 찾기'로만 읽었다). 입력창은 줄바꿈을 지우므로 클립보드 원문을 쓴다.
    final chat = await pastedChatFor(typed);
    if (chat != null) {
      if (!mounted) return;
      _controller.clear();
      ref.read(clipboardOfferProvider.notifier).noteSubmitted(chat);
      await importChatText(context, ref, chat);
      return;
    }
    if (!mounted) return;
    final pending = _livePending();
    final text = pending != null && pending.looksLikeAnswer(typed)
        ? pending.compose(typed)
        : typed;
    await _submit(text, fromField: true);
  }

  /// 마이크 — 누르면 듣기 시작, 듣는 중에 다시 누르면 멈춘다. 최종 결과는 입력창을 채워
  /// 평소 경로로 보낸다(결과 스낵바의 되돌리기·고치기 칩이 잘못 들은 것을 덮는다). 멈춘
  /// 뒤에 온 결과는 입력창에 남길 뿐 보내지 않는다. 기기 밖으로 나가는 것은 알아들은
  /// 글자뿐이다.
  Future<void> _toggleVoice() async {
    _voiceInput ??= ref.read(voiceInputProvider);
    final voice = _voiceInput!;
    if (_voice != null) {
      _voiceStopped = true;
      await voice.stop();
      return;
    }
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final stream = voice.listen(localeId: korean ? 'ko-KR' : 'en-US');
    _voiceStopped = false;
    _voicePartial = '';
    var gotFinal = false;
    var failed = false;
    setState(() {
      _voice = stream.listen(
        (t) {
          if (!mounted) return;
          if (!t.isFinal) {
            setState(() => _voicePartial = t.text);
            return;
          }
          gotFinal = true;
          _fillFromVoice(t.text);
          if (!_voiceStopped) unawaited(_onSubmit());
        },
        onError: (Object e) {
          failed = true;
          final kind = e is VoiceInputException ? e.error : null;
          debugPrint('voice input error: $e');
          showAppSnack(
            messenger,
            kind == VoiceError.nothingHeard
                ? l.voiceNothingHeard
                : l.voiceUnavailable,
            tone: SnackTone.error,
            replace: true,
          );
        },
        onDone: () {
          if (!mounted) return;
          // 최종 결과 없이 끝났다 — 들은 데까지는 입력창에 남기고, 아무것도 못 들었으면
          // 다시 말해 달라고 한다(사용자가 스스로 멈춘 경우는 조용히).
          if (!gotFinal && !failed) {
            if (_voicePartial.isNotEmpty) {
              _fillFromVoice(_voicePartial);
            } else if (!_voiceStopped) {
              showAppSnack(messenger, l.voiceNothingHeard, replace: true);
            }
          }
          setState(() {
            _voice = null;
            _voicePartial = '';
          });
        },
      );
    });
  }

  /// 들은 글자로 입력창을 채운다. 포커스는 주지 않는다 — 말로 넣은 직후 키보드가 올라오면
  /// 안 된다.
  void _fillFromVoice(String text) {
    UsabilityProbe.voiceUsed(); // 사용성 측정: 이어지는 문장 저장을 음성으로 센다
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// 되묻기 답 칩. 날짜·시간 고르기는 고른 값이 답이다.
  Future<void> _answer(ClarifyOption option) async {
    final pending = _livePending();
    if (pending == null || _isLoading) return;
    final String? answer = switch (option.action) {
      ClarifyAction.answer => option.answer,
      ClarifyAction.pickDate => await _pickDate(),
      ClarifyAction.pickTime => await _pickTime(),
    };
    if (answer == null || !mounted || !identical(_pending, pending)) return;
    await _submit(pending.compose(answer), fromField: false);
  }

  Future<String?> _pickDate() async {
    final today = ref.read(currentDayProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(today.year - 1, today.month, today.day),
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    return picked == null ? null : koreanDateAnswer(picked, today: today);
  }

  Future<String?> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    return picked == null ? null : koreanTimeAnswer(picked.hour, picked.minute);
  }

  /// 아직 유효한 되묻기. 시간이 지났으면 내려놓는다.
  PendingClarification? _livePending() {
    final p = _pending;
    if (p != null && p.expiredAt(DateTime.now())) {
      _setPending(null);
      return null;
    }
    return p;
  }

  void _setPending(PendingClarification? p) {
    _pendingExpiry?.cancel();
    _pendingExpiry = p == null
        ? null
        : Timer(PendingClarification.ttl, () {
            if (mounted) setState(() => _pending = null);
          });
    if (mounted) setState(() => _pending = p);
  }

  /// 입력창의 키(macOS 키보드).
  ///   · Esc — 되묻기를 내려놓거나, 이어 쓰기 제안을 닫는다.
  ///   · Tab, 끝에서 → — 이어 쓰기 제안을 받아 입력창을 채운다.
  ///   · 빈 입력창에서 ↑ — 칩 줄로 옮겨 간다(←/→ 로 고르고 ↓·Esc 로 돌아온다).
  ///
  /// 한글 조합 중에는 어떤 키도 가로채지 않는다 — 조합을 끝내거나 취소하는 키를 앱이
  /// 먹으면 IME 가 글자를 마무리하지 못한다.
  KeyEventResult _onFieldKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final value = _controller.value;
    if (value.composing.isValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && _pending != null) {
      _setPending(null);
      return KeyEventResult.handled;
    }
    final completion = _completion();
    if (completion != null) {
      final atEnd =
          value.selection.isCollapsed &&
          value.selection.baseOffset == value.text.length;
      if (key == LogicalKeyboardKey.tab ||
          (key == LogicalKeyboardKey.arrowRight && atEnd)) {
        _fill(completion.completion);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        setState(() => _dismissedFor = value.text);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowUp &&
        (_offer() != null || _clip() != null || _hasChipRow)) {
      _firstChipFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// 계산해 둔 최근 입력 순위(설정이 꺼져 있으면 비어 있다).
  List<InputSuggestion> _ranked() =>
      ref.read(inputSuggestionsProvider).valueOrNull ?? const [];

  /// 칩 줄을 띄울 때 — 입력바에 포커스가 있고 입력창이 비었을 때. 되묻기 중·제출 중·듣는
  /// 중엔 없다.
  bool get _chipRowOpen =>
      _pending == null &&
      !_isLoading &&
      _voice == null &&
      _barFocus.hasFocus &&
      _controller.text.trim().isEmpty;

  /// 빈 입력창에 띄울 최근 입력 칩(지금 탭에 맞는 것부터). 즐겨찾기에 둔 문장은 뺀다.
  List<InputSuggestion> _recent() {
    if (!_chipRowOpen) return const [];
    final pinned = {for (final f in _favorites()) f.key};
    return suggestionsForTab([
      for (final s in _ranked())
        if (!pinned.contains(Favorite.text(s.text).key)) s,
    ], widget.contextTab);
  }

  /// 시간대 제안 다음의 즐겨찾기(별, 둔 순서대로).
  List<Favorite> _favorites() {
    if (!_chipRowOpen) return const [];
    return ref.read(favoritesProvider).valueOrNull ?? const [];
  }

  /// 지금 묻고 있는 즐겨찾기 후보 — 입력창이 비어 있을 때만 보인다.
  Favorite? _offer() {
    if (_pending != null || _isLoading) return null;
    if (_controller.text.trim().isNotEmpty) return null;
    return ref.read(favoriteOfferProvider);
  }

  /// 지금 묻고 있는 복사한(또는 공유받은) 문장 — 입력창이 비어 있을 때만 보인다.
  ClipOffer? _clip() {
    if (_pending != null || _isLoading) return null;
    if (_controller.text.trim().isNotEmpty) return null;
    return ref.read(clipboardOfferProvider);
  }

  /// 칩 줄 맨 앞의 시간대 제안(평소 이 시간쯤 기록하던 지출, 최대 2개).
  List<TimePattern> _patterns() {
    if (!_chipRowOpen) return const [];
    return ref.read(timePatternSuggestionsProvider).valueOrNull ?? const [];
  }

  bool get _hasChipRow =>
      _patterns().isNotEmpty || _favorites().isNotEmpty || _recent().isNotEmpty;

  /// 치는 중인 말을 이어 줄 제안 하나.
  ({String completion, InputSuggestion suggestion})? _completion() {
    final text = _controller.text;
    if (_pending != null || _isLoading || !_focusNode.hasFocus) return null;
    if (text.trim().isEmpty || text == _dismissedFor) return null;
    return bestPrefixMatch(_ranked(), text);
  }

  /// 입력창을 [text] 로 채우고 커서를 끝에 둔다(보내지는 않는다).
  void _fill(String text) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focusNode.requestFocus();
  }

  /// 최근 입력 칩을 길게 누르면 — 고쳐서 입력 / 이 제안 숨기기.
  Future<void> _suggestionMenu(InputSuggestion s, Offset at) async {
    final l = AppLocalizations.of(context)!;
    final canPin = ref.read(favoritesEnabledProvider).valueOrNull ?? false;
    // 이번 실행에서 보낸 문장이면 그때의 근거를 다시 연다.
    final evidence = ref.read(evidenceLogProvider.notifier).of(s.text);
    final choice = await _menuAt(at, [
      PopupMenuItem(value: 'edit', child: Text(l.suggestEdit)),
      if (evidence != null) PopupMenuItem(value: 'why', child: Text(l.evOpen)),
      if (canPin) PopupMenuItem(value: 'pin', child: Text(l.favoriteAdd)),
      PopupMenuItem(value: 'hide', child: Text(l.suggestHide)),
    ]);
    if (!mounted) return;
    if (choice == 'edit') _fill(s.text);
    if (choice == 'why' && evidence != null) {
      await showEvidenceSheet(
        context,
        evidence,
        onTeach: (note) => _teach(note, s.text),
      );
    }
    if (choice == 'pin') await _pinFavorite(Favorite.text(s.text));
    if (choice == 'hide') await _hideSuggestion(s);
  }

  /// 즐겨찾기 칩을 길게 누르면 — (문장은 고쳐서 입력) / 즐겨찾기에서 빼기.
  Future<void> _favoriteMenu(Favorite f, Offset at) async {
    final l = AppLocalizations.of(context)!;
    final choice = await _menuAt(at, [
      if (f.kind == FavoriteKind.text)
        PopupMenuItem(value: 'edit', child: Text(l.suggestEdit)),
      PopupMenuItem(value: 'unpin', child: Text(l.favoriteRemove)),
    ]);
    if (!mounted) return;
    if (choice == 'edit') _fill(f.text!);
    if (choice == 'unpin') await _unpinFavorite(f);
  }

  Future<void> _pinFavorite(Favorite f) async {
    await ref.read(favoritesLearningProvider).store.add(f);
    ref.invalidate(favoritesProvider);
  }

  Future<void> _unpinFavorite(Favorite f) async {
    await ref.read(favoritesLearningProvider).store.remove(f.key);
    ref.invalidate(favoritesProvider);
  }

  /// 즐겨찾기 묻기의 답. 물은 것은 이미 기억해 두었다 — [아니요]면 다시 묻지 않는다.
  /// 답했으면 결과를 본 것이라 가려 두었던 고치기 칩도 내린다(줄이 다시 바뀌지 않게).
  Future<void> _answerOffer(Favorite f, {required bool pin}) async {
    ref.read(favoriteOfferProvider.notifier).clear();
    _setFix(null);
    _focusNode.requestFocus();
    if (pin) await _pinFavorite(f);
  }

  /// 즐겨찾기 칩 — 문장은 평소 경로로 보내고, 간편 입력은 바로 저장한다.
  void _useFavorite(Favorite f) {
    _focusNode.requestFocus();
    if (f.kind == FavoriteKind.text) {
      _submit(f.text!, fromField: false);
    } else {
      _saveDirect(() => saveQuickFavorite(context, f));
    }
  }

  /// 칩에서 바로 저장한다. 앞의 저장 중이거나 방금 저장한 직후에 누른 것은 버린다.
  Future<void> _saveDirect(Future<void> Function() save) async {
    final last = _savedDirectAt;
    if (_savingDirect ||
        (last != null && DateTime.now().difference(last) < _directGap)) {
      return;
    }
    _savingDirect = true;
    try {
      await save();
    } finally {
      _savingDirect = false;
      _savedDirectAt = DateTime.now();
    }
  }

  Future<void> _hideSuggestion(InputSuggestion s) async {
    await ref.read(inputSuggestionStoreProvider).hide(s.key);
    ref.invalidate(inputSuggestionsProvider);
  }

  /// 시간대 제안 칩을 길게 누르면 — 오늘은 아니에요.
  Future<void> _patternMenu(TimePattern p, Offset at) async {
    final l = AppLocalizations.of(context)!;
    final choice = await _menuAt(at, [
      PopupMenuItem(value: 'dismiss', child: Text(l.timePatternNotToday)),
    ]);
    if (!mounted) return;
    if (choice == 'dismiss') await dismissTimePattern(context, p);
  }

  /// 누른 자리(전역 좌표)에 메뉴를 띄운다.
  Future<String?> _menuAt(Offset at, List<PopupMenuEntry<String>> items) {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return Future.value();
    final local = overlay.globalToLocal(at);
    return showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        local.dx,
        local.dy,
        overlay.size.width - local.dx,
        overlay.size.height - local.dy,
      ),
      items: items,
    );
  }

  /// 문장 한 건을 평소 경로로 보낸다. [fromField] 면 입력창이 그 문장의 출처라 소비되면
  /// 비운다. 칩에서 온 문장은 입력창을 건드리지 않되, 처리하지 못하면 그 문장을 입력창에
  /// 남긴다(고쳐서 다시 보낼 수 있게).
  /// 근거 보기에서 '사실은 이래'라고 알려 준 말 — 기억해 두고(다음 입력부터 반영) 그 말로
  /// [original] 문장의 기록을 바로잡는다(서버는 고치기·지우기만 한다, 11-26).
  Future<void> _teach(String note, String original) async {
    await UserNotes.add(note, sentence: original);
    if (!mounted) return;
    await _submit(note, fromField: false, correcting: original);
  }

  Future<void> _submit(
    String text, {
    required bool fromField,
    String? correcting,
  }) async {
    // async 이전에 캡처 — 스낵바 콜백(되돌리기·정정)은 이 위젯보다 오래 살 수 있다.
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    // 답을 보냈으니 앞의 되묻기는 끝났다 — 다시 물으면 결과로 새로 든다. 앞 입력의
    // 즐겨찾기 묻기도 내린다(새 문장을 보냈으면 답하지 않은 것이다).
    _setPending(null);
    _setFix(null);
    container.read(favoriteOfferProvider.notifier).clear();
    container.read(clipboardOfferProvider.notifier).noteSubmitted(text);
    setState(() => _isLoading = true);
    _sparkleCtrl.repeat(reverse: true); // 로딩 동안 스파클 펄스

    // 설정·학습값은 제출할 때 읽는다 — 설정을 바꾸거나 오전/오후를 정정한 바로 다음
    // 제출부터 반영된다(첫 제출도 학습값을 기다린다).
    final draftEnabled = await AppPrefs().draftPreview();
    final ampm = await learnedAmpmPreference(ref);
    // 시작 시각만 말한 일정의 끝을 채울 평소 길이(꺼져 있거나 문장이 길이를 말했으면 null).
    final lengths = await ref
        .read(eventDurationLearningProvider)
        .forSentence(text);
    if (!mounted) return;

    // 한 인스턴스 = 제출 한 건(초안 Future 가 제출 간에 새지 않는다).
    final logic = InputSubmissionController(
      api: ref.read(apiServiceProvider),
      connectivity: ref.read(connectivityProvider),
      onDevice: ref.read(onDeviceLlmProvider),
      ruleBased: ref.read(ruleBasedOfflineLlmProvider),
      interactions: ref.read(interactionRepositoryProvider),
      openTaskExists: (hint) async =>
          await ref.read(tasksRepositoryProvider).findOpenTaskByHint(hint) !=
          null,
    );
    // 제출 한 건에 디스패처 하나 — 이번 제출이 규칙으로 고른 시각(정정 대상)을 모은다.
    final dispatcher = _dispatcher(ampm, lengths);
    var consumed = false;
    // 깨끗이 저장한 한 건이면 기록이 남은 뒤 즐겨찾기로 둘지 묻는다(30일 안에 세 번째일 때).
    String? offerFor;
    try {
      final outcome = await logic.submit(
        text: text,
        contextTab: widget.contextTab,
        draftEnabled: draftEnabled,
        correcting: correcting,
        apply: dispatcher.applyAll,
        // dispose 뒤 clear 는 debug 빌드에서 던져 백엔드 결과 반영을 막는다.
        onInputConsumed: () {
          consumed = true;
          if (mounted && fromField) _controller.clear();
        },
        onDraft: (calls) {
          // 표시 여부는 위젯 판단 — 화면이 떠나 있으면 버린다.
          if (mounted && _isLoading) setState(() => _draft = calls);
        },
      );
      // 평소 길이로 채운 끝은 다음 학습에서 뺀다.
      unawaited(
        container
            .read(eventDurationLearningProvider)
            .noteFilled(dispatcher.applied),
      );
      // 사용성 측정: 문장 길로 저장한 종류를 알린다(측정이 꺼져 있으면 아무 일 없음).
      UsabilityProbe.saved(
        UsabilityMethod.sentence,
        dispatcher.applied.map((r) => r.kind),
      );
      // 화면이 떠났으면 알리지 않는다(예전 _snack 과 같은 규칙). gateMessage 가 context 를 쓴다.
      if (!mounted) return;
      final clarification = outcome.clarification;
      final pending = clarification == null
          ? null
          : PendingClarification.from(
              text: text,
              request: clarification,
              savedOthers: dispatcher.applied.isNotEmpty,
            );
      _setPending(pending);
      final alarmFailed = dispatcher.unscheduledAlarms > 0;
      // 알려 준 말이 기록을 바꾸지 않았으면(습관만 말함·닿지 못함) 기억했다고만 알린다.
      if (correcting != null && dispatcher.applied.isEmpty && pending == null) {
        showAppSnack(messenger, l.evTeachSaved, replace: true);
        return;
      }
      if (pending != null && dispatcher.applied.isEmpty && !alarmFailed) {
        // 질문은 입력바 위에 뜬다 — 같은 질문을 스낵바로 겹쳐 띄우지 않고, 앞 입력의
        // 결과 스낵바도 걷는다(질문과 다른 결과가 같이 보이면 헷갈린다).
        messenger.hideCurrentSnackBar();
        return;
      }
      var (msg, tone) = _outcomeText(
        l,
        outcome,
        dispatcher.applied,
        korean,
        questionShown: pending != null,
        alarmFailed: alarmFailed,
      );
      if (correcting != null && tone == SnackTone.info) {
        msg = '$msg\n${l.evTeachSaved}';
      }
      // 고치기·지우기가 아무것도 바꾸지 않았으면(못 찾음·고르지 않음) 그렇다고 알리고 문장을
      // 남긴다(고쳐서 다시 보낼 수 있게). 바꾼 것이 있으면 둘째 줄로.
      final editNotice = editNoticeText(l, dispatcher.editNotices);
      if (editNotice != null && tone == SnackTone.info) {
        final nothing = dispatcher.applied.isEmpty && !alarmFailed;
        msg = nothing ? editNotice : '$msg\n$editNotice';
        if (nothing && pending == null) consumed = false;
      }
      // 저장·고친 것을 '방금 거'로 기억한다('방금 거 취소'의 대상).
      if (tone == SnackTone.info) {
        rememberLastInput(container, dispatcher.applied);
      }
      // 알람만 맞추지 못했으면 문장을 입력창에 남긴다 — 알림을 켠 뒤 다시 보내면 된다.
      // 되묻기가 떠 있으면 답이 원문과 합쳐 다시 가니 남기지 않는다.
      if (alarmFailed && dispatcher.applied.isEmpty && pending == null) {
        consumed = false;
      }
      if (pending == null &&
          tone == SnackTone.info &&
          dispatcher.applied.length == 1 &&
          dispatcher.applied.single.change == null &&
          dispatcher.applied.single.kind != 'undo') {
        offerFor = text;
      }
      if (pending == null && tone == SnackTone.info) {
        _setFix(
          QuickFix.from(
            dispatcher.applied,
            text,
            today: ref.read(currentDayProvider),
            // 문장에 없어 검증이 지운 시각 — '시각 정하기' 칩으로 제안만 한다.
            removedTime: logic.notes
                .where((n) => n.kind == NoteKind.inventedTimeRemoved)
                .map((n) => n.before)
                .firstOrNull,
            // 때 말로 앱이 넣은 기본 시각 — '종일로' 칩으로 바로 되돌린다.
            partOfDayTime: logic.notes
                .where((n) => n.kind == NoteKind.partOfDayTime)
                .map((n) => n.after)
                .firstOrNull,
          ),
        );
      }
      // 근거 보기 — 저장한 값마다의 출처와 검증이 바꾼 것. 결과 알림의 본문 링크로 열고,
      // 알림이 닫힌 뒤에는 최근 입력 칩의 메뉴로 다시 연다.
      final openEvidence = tone == SnackTone.info
          ? _evidenceOpener(container, text, logic, dispatcher)
          : null;
      if (dispatcher.ambiguousTimes.isNotEmpty) {
        // 오전/오후를 규칙이 고른 시각이 있으면 정정 버튼이 되돌리기보다 먼저다 —
        // 스낵바 버튼은 하나이고, 이 경우 틀렸을 가능성이 가장 큰 것이 그 시각이다.
        showAmpmCorrection(
          messenger: messenger,
          container: container,
          l: l,
          korean: korean,
          ambiguous: dispatcher.ambiguousTimes,
          inputText: text,
          message: msg,
          onDetails: openEvidence,
        );
      } else {
        _showResult(
          messenger,
          container,
          l,
          msg,
          tone,
          dispatcher.applied,
          onDetails: openEvidence,
        );
      }
    } catch (e) {
      debugPrint('parse error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    } finally {
      // 기록이 남은 뒤 최근 입력 제안을 다시 계산한다(방금 보낸 문장이 들어간다).
      final logged = logic.logged;
      final offer = offerFor;
      if (logged != null) {
        unawaited(
          logged.whenComplete(() {
            container.invalidate(inputSuggestionsProvider);
            if (offer != null) unawaited(offerTextFavorite(container, offer));
          }),
        );
      }
      if (mounted) {
        // 처리하지 못한 합친 문장(칩 답·되묻기 답)은 입력창에 남긴다 — 친 말만 남으면
        // 되묻기 맥락 없이 다시 보내게 된다.
        if (!consumed && _controller.text.trim() != text) {
          _controller.text = text;
        }
        _sparkleCtrl
          ..stop()
          ..reset();
        setState(() {
          _draft = null;
          _isLoading = false;
        });
      }
    }
  }

  /// 제출 결과 → 문구와 성격. 흐름의 의미는 컨트롤러가, 문구는 위젯이 안다.
  ///
  /// 저장한 것이 있으면 저장된 값으로 만든 문장("내일 오후 3:00 치과 일정을 넣었어요")이
  /// 먼저다. 기기에서 처리한 경우는 그 사실을 둘째 줄로 덧붙인다(시연 코스 B 의 확인점).
  ///
  /// [questionShown] 이면 되묻기 질문이 입력바 위에 떠 있어 둘째 줄로 덧붙이지 않는다.
  ///
  /// [alarmFailed] 면 맞추지 못한 알람이 있다(알림을 못 쓰는 기기·알림 꺼짐) — '처리했어요'
  /// 라고 하지 않는다. 저장한 것이나 서버 질문이 있으면 그 아래 줄로 덧붙이고, 없으면
  /// 맞출 수 없다는 문구만 오류로 띄운다.
  (String, SnackTone) _outcomeText(
    AppLocalizations l,
    SubmitOutcome outcome,
    List<AppliedRecord> applied,
    bool korean, {
    bool questionShown = false,
    bool alarmFailed = false,
  }) {
    final (msg, tone) = _savedText(
      l,
      outcome,
      applied,
      korean,
      questionShown: questionShown,
    );
    if (!alarmFailed || tone != SnackTone.info) return (msg, tone);
    final question = outcome.kind == SubmitKind.backendDone && !questionShown
        ? _serverMessage(outcome.message)
        : null;
    if (applied.isEmpty && question == null) {
      return (l.alarmUnavailable, SnackTone.error);
    }
    return ('$msg\n${l.alarmUnavailable}', tone);
  }

  (String, SnackTone) _savedText(
    AppLocalizations l,
    SubmitOutcome outcome,
    List<AppliedRecord> applied,
    bool korean, {
    required bool questionShown,
  }) {
    final summary = summarizeApplied(applied, l, korean: korean);
    String done(String notice) =>
        summary == null ? notice : '$summary\n$notice';
    switch (outcome.kind) {
      case SubmitKind.backendDone:
        // 저장과 함께 되묻기 질문이 온 경우('커피 4500원 쓰고 8시 알람' → 지출 + "8시는
        // 오전인가요?") 질문을 둘째 줄로 살린다 — 저장 문장만 보이면 알람이 안 걸린 줄 모른다.
        final server = questionShown ? null : _serverMessage(outcome.message);
        if (summary != null && server != null) {
          return ('$summary\n$server', SnackTone.info);
        }
        return (summary ?? server ?? l.doneMsg, SnackTone.info);
      case SubmitKind.backendRejected:
        return (outcome.message ?? l.failMsg, SnackTone.error);
      case SubmitKind.offlineDone:
        return (done(l.offlineDone), SnackTone.info);
      case SubmitKind.offlineFallback:
        return (done(l.offlineFallbackDone), SnackTone.info);
      case SubmitKind.offlineUnavailable:
        return (l.offlineFail, SnackTone.error);
      case SubmitKind.offlineFallbackFailed:
        return (l.errorMsg, SnackTone.error);
      case SubmitKind.gateFallback:
        return (done(l.gateFallbackDone), SnackTone.info);
      case SubmitKind.gateDenied:
        // 에러가 아니라 안내 — 오류 색을 쓰지 않는다.
        return (gateMessage(context, outcome.gate!), SnackTone.info);
    }
  }

  /// 서버의 일반 완료 문구는 앱 말투(해요체)의 [AppLocalizations.doneMsg] 로 바꾼다.
  /// 되묻기 질문처럼 내용이 있는 문구만 그대로 보여 준다.
  static String? _serverMessage(String? m) {
    final t = m?.trim();
    if (t == null || t.isEmpty) return null;
    if (t == '처리를 완료했습니다.' || t == '처리했어요.') return null;
    return t;
  }

  /// 결과 스낵바. 방금 저장한 것을 전부 깨끗이 지울 수 있으면 '되돌리기'를 단다.
  ///
  /// 떠 있던 스낵바(앞 입력의 정정·되돌리기 포함)는 걷고 바로 띄운다. 줄을 세우면 새
  /// 결과가 최대 6초 늦게 뜨고 그동안 입력이 처리됐는지 알 수 없다. 앞 입력의 정정은
  /// 일정 수정 화면에서 할 수 있다(전시 대본은 정정을 누른 뒤 다음 문장을 보낸다).
  void _showResult(
    ScaffoldMessengerState messenger,
    ProviderContainer container,
    AppLocalizations l,
    String msg,
    SnackTone tone,
    List<AppliedRecord> applied, {
    VoidCallback? onDetails,
  }) {
    final records = List<AppliedRecord>.unmodifiable(applied);
    final undo = tone == SnackTone.info && canUndoAll(records);
    showAppSnack(
      messenger,
      msg,
      tone: tone,
      replace: true,
      detailsLabel: onDetails == null ? null : l.evOpen,
      onDetails: onDetails,
      actionLabel: undo ? l.commonUndo : null,
      onAction: undo
          ? () async {
              try {
                await undoApplied(container, records);
                forgetLastInput(container, records);
                // 지운 것의 고치기 칩은 내린다.
                if (mounted) _setFix(null);
                showAppSnack(
                  messenger,
                  undoneMessage(l, records),
                  replace: true,
                );
              } catch (e) {
                debugPrint('input undo error: $e');
                showAppSnack(
                  messenger,
                  l.errorMsg,
                  tone: SnackTone.error,
                  replace: true,
                );
              }
            }
          : null,
    );
  }

  /// 이번 제출의 근거를 만들어 기록해 두고, 여는 함수를 돌려준다. 반영한 호출이
  /// 없거나 보여 줄 것이 없으면 null.
  VoidCallback? _evidenceOpener(
    ProviderContainer container,
    String submitted,
    InputSubmissionController logic,
    FunctionDispatcher dispatcher,
  ) {
    final read = logic.evidenceText;
    if (read == null) return null;
    final evidence = buildInputEvidence(
      text: read,
      origin: logic.evidenceOrigin,
      calls: dispatcher.batchCalls,
      applied: dispatcher.applied,
      appliedFrom: dispatcher.appliedFrom,
      notes: logic.notes,
      typed: logic.evidenceTyped,
    );
    if (evidence.isEmpty) return null;
    container.read(evidenceLogProvider.notifier).add(submitted, evidence);
    return () {
      // 알림은 입력바보다 오래 살 수 있다 — 화면이 떠났으면 열지 않는다.
      if (mounted) {
        unawaited(
          showEvidenceSheet(
            context,
            evidence,
            onTeach: (note) => _teach(note, submitted),
          ),
        );
      }
    };
  }

  /// 함수 실행 규칙은 [FunctionDispatcher] 가 갖는다. 위젯은 UI 조각만 주입한다.
  FunctionDispatcher _dispatcher(
    Map<int, String> ampmPreference,
    EventLengths? lengths,
  ) {
    final l = AppLocalizations.of(context)!;
    return FunctionDispatcher(
      ref,
      alarmDefaultLabel: l.inputAlarmDefaultLabel,
      ampmPreference: ampmPreference,
      usualEventMinutes: lengths?.minutesFor,
      confirmTasks: () async {
        if (mounted) await TaskConfirmSheet.show(context);
      },
      askPlanConditions: (title, deadline) async => mounted
          ? PlanConditionsSheet.show(
              context,
              title: title,
              initial: PlanConditions(deadline: deadline),
            )
          : null,
      // 고치거나 지울 기록이 여럿이면 고르게 한다(화면이 떠났으면 고르지 않은 것으로).
      chooseTarget: (question) async =>
          mounted ? showTargetChoiceSheet(context, question) : null,
    );
  }

  static bool get _keepsFocusOnSubmit => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  /// 탭별 컨텍스트 힌트 — 각 탭에서 무엇을 말할 수 있는지 예시로 학습시킨다.
  String _hintFor(AppLocalizations l) {
    switch (widget.contextTab) {
      case 'goals':
        return l.inputHintGoals;
      case 'calendar':
        return l.inputHintCalendar;
      case 'expenses':
        return l.inputHintExpenses;
      default:
        return l.inputHint;
    }
  }

  /// 좌측 스파클 아이콘. 로딩 중에는 크기·색(primary→tertiary) 펄스로 'AI 작업 중' 시그널.
  Widget _sparkleIcon(ColorScheme scheme) {
    if (!_isLoading) {
      return Icon(Icons.auto_awesome, size: 18, color: scheme.primary);
    }
    return AnimatedBuilder(
      animation: _sparkleCtrl,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_sparkleCtrl.value);
        return Transform.scale(
          scale: 0.85 + 0.30 * t,
          child: Icon(
            Icons.auto_awesome,
            size: 18,
            color: Color.lerp(scheme.primary, scheme.tertiary, t),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    // 최근 입력 순위·시간대 제안이 다시 계산되면 칩을 다시 그린다(키 처리는 같은 값을
    // 읽는다).
    ref.watch(inputSuggestionsProvider);
    ref.watch(timePatternSuggestionsProvider);
    ref.watch(favoritesProvider);
    ref.watch(favoritesEnabledProvider);
    ref.watch(favoriteOfferProvider);
    ref.watch(clipboardOfferProvider);
    final focused = _barFocus.hasFocus;
    final assist = _assistArea(scheme);
    // 최외곽 1.4px 레이어가 보더 역할: 포커스 시 그라데이션, 평시 outlineVariant.
    return Focus(
      focusNode: _barFocus,
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (_) => setState(() {}),
      child: _frame(scheme, isLight, focused, assist),
    );
  }

  Widget _frame(
    ColorScheme scheme,
    bool isLight,
    bool focused,
    Widget? assist,
  ) {
    // 바깥 여백은 짚어 주기의 '입력바' 자리에서 뺀다(구멍이 알약에 꼭 맞게).
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: KeyedSubtree(
        key: widget.coachTargets?.bar,
        child: _pill(scheme, isLight, focused, assist),
      ),
    );
  }

  Widget _pill(ColorScheme scheme, bool isLight, bool focused, Widget? assist) {
    return Container(
      padding: const EdgeInsets.all(1.4),
      decoration: BoxDecoration(
        // 한 줄일 때는 거의 알약, 초안 줄이 붙어 키가 커져도 둥근 사각형으로 남는다
        // (full 이면 키가 클 때 모양이 갑자기 큰 알약으로 바뀐다).
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: focused
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.primary, scheme.tertiary, scheme.primary],
              )
            : null,
        // 평소 테두리도 카드·머리줄과 같은 또렷한 선(11-26).
        color: focused ? null : AppLines.strong(scheme),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_innerRadius),
        child: BackdropFilter(
          // 입력바가 스크롤 콘텐츠 위에 떠 있어 뒤 내용이 실제로 비쳐 보인다.
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            // 양 끝 동그라미 버튼(+·마이크, 48 안의 40)이 위아래와 같은 8pt 간격으로 알약 끝에
            // 맞게 좌우 여백을 4 로 둔다(11-26, 예전 16 이라 버튼이 안쪽으로 들어가 보였다).
            padding: const EdgeInsets.symmetric(
              horizontal: _sidePad,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: isLight ? 0.75 : 0.65),
              borderRadius: BorderRadius.circular(_innerRadius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 칩을 마우스로 눌러도 입력창 포커스가 풀리지 않게 같은 탭 영역으로 묶는다
                // (데스크톱은 입력창 밖을 누르면 포커스를 놓는다 — 칩 줄이 누르는 사이 사라진다).
                // 칩 줄·초안 줄은 예전처럼 안쪽 16 에서 시작한다.
                if (assist != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _rowInset - _sidePad,
                    ),
                    child: TextFieldTapRegion(child: assist),
                  ),
                if (_draft != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _rowInset - _sidePad,
                    ),
                    child: _draftStrip(scheme),
                  ),
                Row(
                  children: [
                    // 추가(+) — 간편 입력 시트를 지금 탭의 종류로 연다(가계부 지출, 캘린더 일정,
                    // 목표 목표). 탭마다 머리줄에 따로 있던 + 를 여기 하나로 모았다(11-26).
                    IconButton.filledTonal(
                      key: widget.coachTargets?.plus,
                      tooltip: AppLocalizations.of(context)!.quickEntry,
                      icon: const Icon(Icons.add_rounded, size: 22),
                      onPressed: () => openQuickEntry(
                        context,
                        quickKindForTab(widget.contextTab),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _sparkleIcon(scheme),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        // 듣는 동안은 치지 못한다 — 들리는 말이 힌트 자리에 회색으로 보인다.
                        readOnly: _voice != null,
                        decoration: InputDecoration(
                          hintText: _voice != null
                              ? (_voicePartial.isEmpty
                                    ? AppLocalizations.of(
                                        context,
                                      )!.voiceListening
                                    : _voicePartial)
                              : _pending != null
                              ? AppLocalizations.of(context)!.clarifyAnswerHint
                              : _hintFor(AppLocalizations.of(context)!),
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                        onSubmitted: (_) => _onSubmit(),
                        // 데스크톱은 보낸 뒤에도 입력창에 남는다 — 키보드로 연달아 입력하고
                        // 최근 입력 칩도 바로 다시 뜬다. 휴대폰은 기본대로 키보드를 내린다.
                        onEditingComplete: _keepsFocusOnSubmit ? () {} : null,
                        textInputAction: TextInputAction.send,
                      ),
                    ),
                    // 마이크는 입력창 바로 옆 — 말은 결국 입력창의 글이 된다(11-26, 오른쪽 끝의
                    // 눈에 띄는 자리는 더 자주 쓰는 사진에 내주었다). 글을 치는 동안·보내는
                    // 중에는 입력창이 좁아지지 않게 숨긴다. 사진을 못 읽는 기기에서는 예전처럼
                    // 오른쪽 끝에 선다(_trailingButton).
                    if (PlatformCaps.receiptOcr &&
                        !_isLoading &&
                        (_voice != null || _controller.text.trim().isEmpty))
                      _micButton(AppLocalizations.of(context)!, filled: false),
                    // 도는 표시도 마이크와 같은 48 칸 가운데에 둔다(끝 간격이 바뀌지 않게).
                    _isLoading
                        ? const SizedBox.square(
                            dimension: 48,
                            child: Center(
                              child: SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          )
                        : _trailingButton(AppLocalizations.of(context)!),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 입력창 오른쪽 끝 버튼 — 글자가 있으면 보내기, 비어 있으면 사진(가장 자주 쓰는 입구라
  /// 눈에 띄게 채운다). 사진을 못 읽는 기기에서는 그 자리를 마이크가 쓴다. 보낼 것이 없을 때의
  /// 자리를 나눠 쓰므로 320dp 에서도 입력창이 좁아지지 않는다.
  Widget _trailingButton(AppLocalizations l) {
    final listening = _voice != null;
    if (listening || _controller.text.trim().isEmpty) {
      if (!PlatformCaps.receiptOcr) return _micButton(l, filled: true);
      return IconButton.filled(
        key: widget.coachTargets?.photo,
        tooltip: l.photoButton,
        icon: const Icon(Icons.photo_camera_outlined),
        // 듣는 동안은 사진을 열지 않는다(자리는 그대로 두어 버튼이 움직이지 않게).
        onPressed: listening
            ? null
            : () => readPhoto(context, ref, tab: widget.contextTab),
      );
    }
    return IconButton.filled(
      tooltip: l.a11ySend,
      icon: const Icon(Icons.arrow_upward_rounded),
      onPressed: _onSubmit,
    );
  }

  /// 마이크 — 누르면 듣고, 듣는 중에 누르면 멈춘다.
  Widget _micButton(AppLocalizations l, {required bool filled}) {
    final listening = _voice != null;
    return VoiceMicButton(
      key: widget.coachTargets?.mic,
      listening: listening,
      filled: filled,
      tooltip: listening ? l.voiceStop : l.voiceStart,
      onPressed: _toggleVoice,
    );
  }

  /// 입력창 위 한 줄 — 되묻기 > 이어 쓰기 제안 > 즐겨찾기 묻기 > 방금 저장한 것 고치기 >
  /// 복사한 문장 > 칩 줄(시간대 제안·즐겨찾기·최근 입력) 순으로 하나만 띄운다.
  Widget? _assistArea(ColorScheme scheme) {
    final pending = _pending;
    if (pending != null) return _clarifyPanel(pending);
    final completion = _completion();
    if (completion != null) {
      return _completionRow(scheme, completion.completion);
    }
    // 세 번째로 같은 것을 저장한 직후다 — 고치기 칩보다 먼저 한 번 묻는다(같은 문장을 세 번
    // 저장했으면 읽힌 결과도 맞았을 가능성이 크다).
    final offer = _offer();
    if (offer != null) return _offerRow(scheme, offer);
    final fix = _fix;
    if (fix != null && !_isLoading) return _fixRow(scheme, fix);
    final clip = _clip();
    if (clip != null) return _clipRow(scheme, clip);
    final patterns = _patterns();
    final favorites = _favorites();
    final recent = _recent();
    if (patterns.isNotEmpty || favorites.isNotEmpty || recent.isNotEmpty) {
      return _recentRow(scheme, patterns, favorites, recent);
    }
    return null;
  }

  void _setFix(QuickFix? fix) {
    _fixTimer?.cancel();
    _fixTimer = fix == null ? null : Timer(quickFixShown, () => _setFix(null));
    if (mounted) setState(() => _fix = fix);
  }

  /// 방금 저장한 것의 고치기 칩. 마우스가 올라가 있는 동안은 내려가지 않는다.
  Widget _fixRow(ColorScheme scheme, QuickFix fix) {
    final l = AppLocalizations.of(context)!;
    final r = fix.record;
    final today = ref.read(currentDayProvider);
    final other = fix.otherDay(today);
    final otherLabel = other == ymd(today)
        ? l.fixToToday
        : (r.kind == 'expense' ? l.fixToYesterday : l.fixToTomorrow);
    return MouseRegion(
      onEnter: (_) => _fixTimer?.cancel(),
      onExit: (_) {
        if (_fix != null) _setFix(_fix);
      },
      child: AssistChipRow(
        leading: Tooltip(
          message: l.fixHint,
          child: Icon(
            Icons.edit_outlined,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
        ),
        children: [
          if (fix.moveDay)
            AssistChip(
              icon: Icons.event_outlined,
              label: otherLabel,
              onPressed: () => _moveDay(fix, other),
            ),
          if (fix.recategorize)
            Builder(
              builder: (chip) => AssistChip(
                icon: Icons.sell_outlined,
                label: l.fixCategory(r.category ?? l.otherCategory),
                onPressed: () => _pickCategory(chip, fix),
              ),
            ),
          if (fix.clearEnd)
            AssistChip(
              icon: Icons.timer_off_outlined,
              label: l.fixClearEnd,
              onPressed: () => _clearEnd(fix),
            ),
          if (fix.suggestTime case final time?)
            AssistChip(
              icon: Icons.schedule_outlined,
              label: l.fixSetTime(clockLabel(time, korean: _korean)),
              onPressed: () => _setTime(fix, time),
            ),
          if (fix.allDay)
            AssistChip(
              key: const Key('fix-all-day'),
              icon: Icons.event_available_outlined,
              label: l.fixAllDay,
              onPressed: () => _clearTime(fix),
            ),
        ],
      ),
    );
  }

  /// 날짜 칩 — 저장한 행의 날짜를 그 자리에서 옮긴다(일정은 알림도 새 날짜로).
  Future<void> _moveDay(QuickFix fix, String day) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final today = ymd(ref.read(currentDayProvider));
    final r = fix.record;
    try {
      final next = await container
          .read(recordCorrectionServiceProvider)
          .moveTo(r, day);
      _refreshAfterFix(container, r, next);
      if (mounted) _setFix(fix.withRecord(next));
      // 결과 스낵바를 걷고 바로 알린다(줄 세우면 6초 뒤에야 뜬다). 고친 것을 되돌리는
      // 길은 바뀐 칩('오늘로')이다.
      showAppSnack(
        messenger,
        day == today
            ? l.fixMovedToday
            : (r.kind == 'expense' ? l.fixMovedYesterday : l.fixMovedTomorrow),
        replace: true,
      );
    } catch (e) {
      debugPrint('quick fix (day) error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  bool get _korean => Localizations.localeOf(context).languageCode == 'ko';

  /// 시각 정하기 칩 — 문장에 없어 종일로 저장한 일정에, 모델이 넣었던 시각을 사용자가 골라서 넣는다.
  Future<void> _setTime(QuickFix fix, String time) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final label = clockLabel(time, korean: _korean);
    final r = fix.record;
    try {
      final next = await container
          .read(recordCorrectionServiceProvider)
          .setTime(r, time);
      _refreshAfterFix(container, r, next);
      final rest = fix.withRecord(next);
      if (mounted) _setFix(rest.isEmpty ? null : rest);
      showAppSnack(messenger, l.fixTimeSet(label), replace: true);
    } catch (e) {
      debugPrint('quick fix (time) error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  /// 종일로 칩 — 때 말('저녁')로 앱이 넣은 기본 시각을 비워 종일 일정으로 둔다.
  Future<void> _clearTime(QuickFix fix) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final r = fix.record;
    try {
      final next = await container
          .read(recordCorrectionServiceProvider)
          .clearTime(r);
      _refreshAfterFix(container, r, next);
      final rest = fix.withRecord(next);
      if (mounted) _setFix(rest.isEmpty ? null : rest);
      showAppSnack(messenger, l.fixAllDayDone, replace: true);
    } catch (e) {
      debugPrint('quick fix (all day) error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  /// 끝 시각 빼기 칩 — 평소 길이로 채운 끝을 지우고 시작 시각만 남긴다.
  Future<void> _clearEnd(QuickFix fix) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final r = fix.record;
    try {
      final next = await container
          .read(recordCorrectionServiceProvider)
          .clearEnd(r);
      _refreshAfterFix(container, r, next);
      final rest = fix.withRecord(next);
      if (mounted) _setFix(rest.isEmpty ? null : rest);
      showAppSnack(messenger, l.fixEndCleared, replace: true);
    } catch (e) {
      debugPrint('quick fix (end) error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  /// 분류 칩 — 아는 분류와 이번 달에 쓴 분류, 기타 중에서 고른다.
  Future<void> _pickCategory(BuildContext chip, QuickFix fix) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final r = fix.record;
    final box = chip.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    _fixTimer?.cancel(); // 메뉴를 보는 동안 칩 줄이 내려가지 않게
    final used = <String>[];
    try {
      final month = r.month ?? ym(ref.read(currentDayProvider));
      for (final e in await container.read(expensesProvider(month).future)) {
        final c = e['category'];
        if (c is String && c.trim().isNotEmpty) used.add(c.trim());
      }
    } catch (e) {
      debugPrint('quick fix categories unavailable: $e');
    }
    final names = {...knownExpenseCategories, ...used}.toList();
    if (!mounted) return;
    const other = '';
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final c in [...names, other])
          CheckedPopupMenuItem(
            value: c,
            checked: (r.category ?? other) == c,
            child: Text(c == other ? l.otherCategory : c),
          ),
      ],
    );
    if (!mounted) return;
    if (choice == null || choice == (r.category ?? other)) {
      _setFix(_fix); // 타이머를 다시 건다
      return;
    }
    final category = choice == other ? null : choice;
    try {
      final next = await container
          .read(recordCorrectionServiceProvider)
          .recategorize(r, category);
      _refreshAfterFix(container, r, next);
      if (mounted) _setFix(fix.withRecord(next));
      final label = category ?? l.otherCategory;
      showAppSnack(
        messenger,
        l.fixCategoryChanged(label, korean ? josaRo(label) : ''),
        replace: true,
      );
    } catch (e) {
      debugPrint('quick fix (category) error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    }
  }

  /// 고친 행을 화면에 반영한다(지출은 옮기기 전·후의 달 모두).
  void _refreshAfterFix(
    ProviderContainer container,
    AppliedRecord before,
    AppliedRecord after,
  ) {
    if (before.kind == 'expense') {
      invalidateMoneyRelatedIn(container, month: before.month, income: false);
      if (after.month != before.month) {
        invalidateMoneyRelatedIn(container, month: after.month, income: false);
      }
    } else {
      invalidateCalendarRelatedIn(container);
    }
  }

  /// 치는 중인 말의 이어 쓰기 제안. 누르거나 Tab·→ 로 입력창을 채운다(보내지는 않는다).
  Widget _completionRow(ColorScheme scheme, String completion) {
    final l = AppLocalizations.of(context)!;
    return AssistChipRow(
      leading: Icon(
        Icons.keyboard_tab_rounded,
        size: 16,
        color: scheme.onSurfaceVariant,
      ),
      children: [
        AssistChip(
          label: completion,
          tooltip: l.suggestAccept,
          onPressed: () => _fill(completion),
        ),
      ],
    );
  }

  /// 빈 입력창의 칩 줄. 맨 앞은 시간대 제안 — 누르면 바로 기록하고(되돌리기 스낵바),
  /// 오른쪽 클릭·길게 누르기로 오늘은 숨긴다. 그다음 즐겨찾기(별) — 누르면 바로 보내거나
  /// 저장하고, 오른쪽 클릭·길게 누르기로 뺀다. 그다음 최근·자주 쓰는 입력 — 누르면 바로
  /// 보내고(되돌리기는 그대로), 오른쪽 클릭·길게 누르기로 고쳐서 입력하거나 숨긴다.
  Widget _recentRow(
    ColorScheme scheme,
    List<TimePattern> patterns,
    List<Favorite> favorites,
    List<InputSuggestion> recent,
  ) {
    final l = AppLocalizations.of(context)!;
    // 첫 칩이 ↑ 로 옮겨 갈 자리다.
    final chips = <Widget Function(FocusNode?)>[
      for (final p in patterns)
        (focus) => AssistChip(
          focusNode: focus,
          icon: Icons.schedule_rounded,
          label: l.timePatternChip(
            slotLabel(l, p.slot),
            patternWhat(l, p),
            l.amountWon(p.amount),
          ),
          tooltip: l.timePatternChipTooltip,
          onPressed: () {
            _focusNode.requestFocus();
            _saveDirect(() => recordTimePattern(context, p));
          },
          onLongPress: (at) => _patternMenu(p, at),
          semanticActions: {
            CustomSemanticsAction(label: l.timePatternNotToday): () =>
                dismissTimePattern(context, p),
          },
        ),
      for (final f in favorites)
        (focus) => AssistChip(
          focusNode: focus,
          icon: Icons.star_rounded,
          label: favoriteLabel(l, f),
          tooltip: l.favoriteChipTooltip,
          onPressed: () => _useFavorite(f),
          onLongPress: (at) => _favoriteMenu(f, at),
          semanticActions: {
            if (f.kind == FavoriteKind.text)
              CustomSemanticsAction(label: l.suggestEdit): () => _fill(f.text!),
            CustomSemanticsAction(label: l.favoriteRemove): () =>
                _unpinFavorite(f),
          },
        ),
      for (final s in recent)
        (focus) => AssistChip(
          focusNode: focus,
          label: s.text,
          onPressed: () {
            // 보내는 동안 칩 줄이 내려가므로 포커스를 입력창에 돌려 둔다.
            _focusNode.requestFocus();
            _submit(s.text, fromField: false);
          },
          onLongPress: (at) => _suggestionMenu(s, at),
          semanticActions: {
            CustomSemanticsAction(label: l.suggestEdit): () => _fill(s.text),
            if (ref.read(evidenceLogProvider.notifier).of(s.text)
                case final evidence?)
              CustomSemanticsAction(label: l.evOpen): () => showEvidenceSheet(
                context,
                evidence,
                onTeach: (note) => _teach(note, s.text),
              ),
            CustomSemanticsAction(label: l.suggestHide): () =>
                _hideSuggestion(s),
          },
        ),
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _focusNode.requestFocus(),
      },
      child: AssistChipRow(
        leading: Tooltip(
          message: l.suggestRecent,
          child: Icon(
            Icons.history_rounded,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
        ),
        children: [
          for (final (i, chip) in chips.indexed)
            chip(i == 0 ? _firstChipFocus : null),
        ],
      ),
    );
  }

  /// "복사한 문장: '내일 7시 강남역 저녁'"(다른 앱에서 공유받았으면 "공유한 문장: '…'")
  /// [넣기] [×]. [넣기]는 평소 경로로 보내고(되돌리기·고치기 칩이 실수를 덮는다), 길게 누르면
  /// 고쳐서 입력한다.
  Widget _clipRow(ColorScheme scheme, ClipOffer clip) {
    final l = AppLocalizations.of(context)!;
    final chars = clip.text.characters;
    final shown = chars.length > 24 ? '${chars.take(24)}…' : clip.text;
    final shared = clip.source == ClipSource.share;
    if (clip.chat != null) return _chatClipRow(scheme, clip, shown, shared);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _focusNode.requestFocus(),
      },
      child: AssistChipRow(
        leading: Icon(
          shared ? Icons.share_rounded : Icons.content_paste_rounded,
          size: 16,
          color: scheme.onSurfaceVariant,
        ),
        children: [
          GestureDetector(
            onLongPressStart: (d) => _clipMenu(d.globalPosition),
            child: Text(
              shared ? l.shareOffer(shown) : l.clipboardOffer(shown),
              style: AppType.size(
                Theme.of(context).textTheme.labelMedium,
              ).copyWith(color: scheme.onSurface),
            ),
          ),
          AssistChip(
            focusNode: _firstChipFocus,
            icon: Icons.arrow_upward_rounded,
            label: l.clipboardInsert,
            onPressed: _insertClip,
            onLongPress: _clipMenu,
            semanticActions: {
              CustomSemanticsAction(label: l.suggestEdit): _editClip,
            },
          ),
          IconButton(
            tooltip: l.clipboardDismiss,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.close_rounded),
            onPressed: () =>
                ref.read(clipboardOfferProvider.notifier).dismiss(),
          ),
        ],
      ),
    );
  }

  /// "복사한 대화: '…'" [대화에서 찾기] [×] — 대화는 입력바로 넣지 않고 대화 읽기로 보낸다.
  Widget _chatClipRow(
    ColorScheme scheme,
    ClipOffer clip,
    String shown,
    bool shared,
  ) {
    final l = AppLocalizations.of(context)!;
    return AssistChipRow(
      leading: Icon(
        Icons.forum_outlined,
        size: 16,
        color: scheme.onSurfaceVariant,
      ),
      children: [
        Text(
          shared ? l.chatOfferShared(shown) : l.chatOfferClipboard(shown),
          style: AppType.size(
            Theme.of(context).textTheme.labelMedium,
          ).copyWith(color: scheme.onSurface),
        ),
        AssistChip(
          focusNode: _firstChipFocus,
          icon: Icons.search_rounded,
          label: l.chatOfferAction,
          onPressed: () {
            final raw = ref.read(clipboardOfferProvider.notifier).takeChat();
            if (raw != null) importChatText(context, ref, raw);
          },
        ),
        IconButton(
          tooltip: l.clipboardDismiss,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => ref.read(clipboardOfferProvider.notifier).dismiss(),
        ),
      ],
    );
  }

  void _insertClip() {
    final text = ref.read(clipboardOfferProvider.notifier).take();
    if (text == null) return;
    _focusNode.requestFocus();
    _submit(text, fromField: false);
  }

  void _editClip() {
    final text = ref.read(clipboardOfferProvider.notifier).take();
    if (text != null) _fill(text);
  }

  Future<void> _clipMenu(Offset at) async {
    final l = AppLocalizations.of(context)!;
    final choice = await _menuAt(at, [
      PopupMenuItem(value: 'edit', child: Text(l.suggestEdit)),
    ]);
    if (mounted && choice == 'edit') _editClip();
  }

  /// "'커피 4500'을 즐겨찾기로 둘까요?" [두기] [아니요]. 한 번만 묻는다.
  Widget _offerRow(ColorScheme scheme, Favorite f) {
    final l = AppLocalizations.of(context)!;
    final label = favoriteLabel(l, f);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _focusNode.requestFocus(),
      },
      child: AssistChipRow(
        leading: Icon(
          Icons.star_outline_rounded,
          size: 16,
          color: scheme.primary,
        ),
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              l.favoriteOffer(label, josaEulReul(label)),
              style: AppType.size(
                Theme.of(context).textTheme.labelMedium,
              ).copyWith(color: scheme.onSurface),
            ),
          ),
          AssistChip(
            focusNode: _firstChipFocus,
            icon: Icons.star_rounded,
            label: l.favoriteOfferPin,
            onPressed: () => _answerOffer(f, pin: true),
          ),
          AssistChip(
            label: l.favoriteOfferNo,
            onPressed: () => _answerOffer(f, pin: false),
          ),
        ],
      ),
    );
  }

  /// 되묻기 질문과 답 칩. 칩을 누르면 원문과 합친 문장을 바로 보낸다.
  Widget _clarifyPanel(PendingClarification pending) {
    final l = AppLocalizations.of(context)!;
    final options = pending.options(
      goalTitles: pending.kind == ClarifyKind.goal ? _goalTitles() : const [],
      taskTitles: pending.kind == ClarifyKind.task ? _taskTitles() : const [],
    );
    // Esc 는 칩에 포커스가 있을 때도 되묻기를 내려놓는다(입력창의 Esc 는 _onFieldKey).
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _setPending(null),
      },
      child: ClarifyPanel(
        question: pending.request.question,
        cancelTooltip: l.clarifyDismiss,
        onCancel: () => _setPending(null),
        chips: [
          for (final o in options)
            AssistChip(
              label: _optionLabel(l, pending, o),
              icon: switch (o.action) {
                ClarifyAction.pickDate => Icons.event_outlined,
                ClarifyAction.pickTime => Icons.schedule_outlined,
                ClarifyAction.answer => null,
              },
              onPressed: _isLoading ? null : () => _answer(o),
            ),
        ],
      ),
    );
  }

  String _optionLabel(
    AppLocalizations l,
    PendingClarification pending,
    ClarifyOption o,
  ) {
    switch (o.action) {
      case ClarifyAction.pickDate:
        return l.clarifyPickDate;
      case ClarifyAction.pickTime:
        return l.clarifyPickTime;
      case ClarifyAction.answer:
        final hour = pending.hour;
        if (o.pm != null && hour != null) {
          return o.pm! ? l.clarifyPm(hour) : l.clarifyAm(hour);
        }
        if (o.dayOffset != null) {
          return switch (o.dayOffset) {
            0 => l.clarifyToday,
            1 => l.clarifyTomorrow,
            _ => l.clarifyDayAfter,
          };
        }
        if (o.hour != null) {
          return MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay(hour: o.hour!, minute: o.minute));
        }
        return o.answer; // 목표·할 일 제목
    }
  }

  /// 진행 중인 목표 제목(최근 만든 것부터).
  List<String> _goalTitles() => [
    for (final g in ref.watch(activeGoalsProvider).valueOrNull ?? const [])
      if (g['title'] is String) g['title'] as String,
  ];

  /// 오늘의 열린 할 일, 그다음 밀린 할 일(최근 것부터).
  List<String> _taskTitles() {
    final today = ref.watch(todayTasksProvider).valueOrNull ?? const [];
    final overdue = [...?ref.watch(overdueTasksProvider).valueOrNull]
      ..sort(
        (a, b) => '${b['scheduled_date']}'.compareTo('${a['scheduled_date']}'),
      );
    return [
      for (final t in [...today, ...overdue])
        if (t['title'] is String) t['title'] as String,
    ];
  }

  /// 온디바이스가 먼저 읽어낸 초안 표시(확정 전 — 저장되지 않았다).
  ///
  /// 백엔드 응답이 오면 사라지고 그 결과가 실제로 반영된다. 사용자가 '무엇으로
  /// 읽혔는지'를 대기 중에 먼저 보게 해 체감 지연을 줄이는 것이 목적이다.
  Widget _draftStrip(ColorScheme scheme) {
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
      child: Row(
        children: [
          Icon(Icons.bolt_outlined, size: 14, color: scheme.tertiary),
          const SizedBox(width: 4),
          Text(
            l.draftBadge,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.tertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _draft!.map((c) => _draftLabel(l, c)).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  String _draftLabel(AppLocalizations l, Map<String, dynamic> call) {
    final args = call['arguments'] as Map? ?? const {};
    switch (call['name']) {
      case 'add_expense':
        return '${l.expenseLabel} ${l.amountWon(FunctionDispatcher.asInt(args['amount']))}';
      case 'add_income':
        return '${l.incomeLabel} ${l.amountWon(FunctionDispatcher.asInt(args['amount']))}';
      case 'add_calendar':
        return (args['title'] as String?)?.trim().isNotEmpty == true
            ? args['title'] as String
            : l.calTitle;
      case 'set_alarm':
        return (args['label'] as String?)?.trim().isNotEmpty == true
            ? args['label'] as String
            : l.inputAlarmDefaultLabel;
      default:
        return '${call['name']}';
    }
  }
}

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/prewarm_service.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/gate_message.dart';
import '../../goals/widgets/task_confirm_sheet.dart';
import '../data/applied_record.dart';
import '../data/function_dispatcher.dart';
import '../data/input_result_summary.dart';
import '../data/input_submission_controller.dart';
import '../data/input_undo.dart';
import 'ampm_correction_snack.dart';

/// 모든 탭 하단 고정 자연어 입력바.
///
/// 제출 흐름(온라인 ↔ 온디바이스 강등·초안 경합·상호작용 로깅)은
/// [InputSubmissionController] 가 소유한다. 이 위젯이 가진 것은 UI 뿐이다 —
/// 입력창·애니메이션·초안 스트립·스낵바, 그리고 결과(SubmitOutcome)→문구 매핑.
/// 바깥 테두리(1.4) 안쪽 모서리 — 바깥과 같은 중심으로 맞춘다.
const double _innerRadius = AppRadius.xl - 1.4;

class BottomInputBar extends ConsumerStatefulWidget {
  const BottomInputBar({super.key, this.contextTab = 'home'});

  final String contextTab;

  @override
  ConsumerState<BottomInputBar> createState() => _BottomInputBarState();
}

class _BottomInputBarState extends ConsumerState<BottomInputBar>
    with SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isLoading = false;

  // 로딩 중 스파클 아이콘 펄스용(왕복 반복). 평상시에는 정지 상태.
  late final AnimationController _sparkleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// 온디바이스 선행 초안 사용 여부(설정, 기본 off).
  bool _draftEnabled = false;

  /// 화면에 떠 있는 초안(확정 전). DB 에는 절대 쓰지 않는다.
  List<Map<String, dynamic>>? _draft;

  @override
  void initState() {
    super.initState();
    AppPrefs().draftPreview().then((v) {
      if (mounted) setState(() => _draftEnabled = v);
    });
    // 포커스 = 곧 제출할 신호 → 백엔드 프리웜(콜드 웨이크업 비용 선지불).
    // 같은 리스너에서 setState 로 포커스 그라데이션 보더도 토글한다.
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) PrewarmService.ping();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sparkleCtrl.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (_isLoading) return; // IME send 연타로 인한 중복 제출 방지
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    // async 이전에 캡처 — 스낵바 콜백(되돌리기·정정)은 이 위젯보다 오래 살 수 있다.
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    setState(() => _isLoading = true);
    _sparkleCtrl.repeat(reverse: true); // 로딩 동안 스파클 펄스

    // 한 인스턴스 = 제출 한 건(초안 Future 가 제출 간에 새지 않는다).
    final logic = InputSubmissionController(
      api: ref.read(apiServiceProvider),
      connectivity: ref.read(connectivityProvider),
      onDevice: ref.read(onDeviceLlmProvider),
      ruleBased: ref.read(ruleBasedOfflineLlmProvider),
      interactions: ref.read(interactionRepositoryProvider),
    );
    // 제출 한 건에 디스패처 하나 — 이번 제출이 규칙으로 고른 시각(정정 대상)을 모은다.
    final dispatcher = _dispatcher();
    try {
      final outcome = await logic.submit(
        text: text,
        contextTab: widget.contextTab,
        draftEnabled: _draftEnabled,
        apply: dispatcher.applyAll,
        // dispose 뒤 clear 는 debug 빌드에서 던져 백엔드 결과 반영을 막는다.
        onInputConsumed: () {
          if (mounted) _controller.clear();
        },
        onDraft: (calls) {
          // 표시 여부는 위젯 판단 — 화면이 떠나 있으면 버린다.
          if (mounted && _isLoading) setState(() => _draft = calls);
        },
      );
      // 화면이 떠났으면 알리지 않는다(예전 _snack 과 같은 규칙). gateMessage 가 context 를 쓴다.
      if (!mounted) return;
      final (msg, tone) = _outcomeText(l, outcome, dispatcher.applied, korean);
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
        );
      } else {
        _showResult(messenger, container, l, msg, tone, dispatcher.applied);
      }
    } catch (e) {
      debugPrint('parse error: $e');
      showAppSnack(messenger, l.errorMsg, tone: SnackTone.error, replace: true);
    } finally {
      if (mounted) {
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
  (String, SnackTone) _outcomeText(
    AppLocalizations l,
    SubmitOutcome outcome,
    List<AppliedRecord> applied,
    bool korean,
  ) {
    final summary = summarizeApplied(applied, l, korean: korean);
    String done(String notice) =>
        summary == null ? notice : '$summary\n$notice';
    switch (outcome.kind) {
      case SubmitKind.backendDone:
        // 저장과 함께 되묻기 질문이 온 경우('커피 4500원 쓰고 8시 알람' → 지출 + "8시는
        // 오전인가요?") 질문을 둘째 줄로 살린다 — 저장 문장만 보이면 알람이 안 걸린 줄 모른다.
        final server = _serverMessage(outcome.message);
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
    List<AppliedRecord> applied,
  ) {
    final records = List<AppliedRecord>.unmodifiable(applied);
    final undo = tone == SnackTone.info && canUndoAll(records);
    showAppSnack(
      messenger,
      msg,
      tone: tone,
      replace: true,
      actionLabel: undo ? l.commonUndo : null,
      onAction: undo
          ? () async {
              try {
                await undoApplied(container, records);
                showAppSnack(messenger, l.resUndone, replace: true);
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

  /// 함수 실행 규칙은 [FunctionDispatcher] 가 갖는다. 위젯은 UI 조각만 주입한다.
  FunctionDispatcher _dispatcher() {
    final l = AppLocalizations.of(context)!;
    return FunctionDispatcher(
      ref,
      alarmDefaultLabel: l.inputAlarmDefaultLabel,
      // 아직 로드 전이면 빈 선호 — 규칙 기본값 그대로(틀려도 원탭으로 고친다).
      ampmPreference: ref.read(ampmPreferenceProvider).valueOrNull ?? const {},
      confirmTasks: () async {
        if (mounted) await TaskConfirmSheet.show(context);
      },
    );
  }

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
    final focused = _focusNode.hasFocus;
    // 최외곽 1.4px 레이어가 보더 역할: 포커스 시 그라데이션, 평시 outlineVariant.
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
        color: focused ? null : scheme.outlineVariant,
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: isLight ? 0.75 : 0.65),
              borderRadius: BorderRadius.circular(_innerRadius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_draft != null) _draftStrip(scheme),
                Row(
                  children: [
                    const SizedBox(width: 4),
                    _sparkleIcon(scheme),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        decoration: InputDecoration(
                          hintText: _hintFor(AppLocalizations.of(context)!),
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                        onSubmitted: (_) => _onSubmit(),
                        textInputAction: TextInputAction.send,
                      ),
                    ),
                    _isLoading
                        ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton.filled(
                            tooltip: AppLocalizations.of(context)!.a11ySend,
                            icon: const Icon(Icons.arrow_upward_rounded),
                            onPressed: _onSubmit,
                          ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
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

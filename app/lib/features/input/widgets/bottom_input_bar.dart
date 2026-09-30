import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/prewarm_service.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/gate_message.dart';
import '../../../shared/korean_josa.dart';
import '../../goals/widgets/task_confirm_sheet.dart';
import '../data/ampm_correction.dart';
import '../data/function_dispatcher.dart';
import '../data/input_submission_controller.dart';

/// 모든 탭 하단 고정 자연어 입력바.
///
/// 제출 흐름(온라인 ↔ 온디바이스 강등·초안 경합·상호작용 로깅)은
/// [InputSubmissionController] 가 소유한다. 이 위젯이 가진 것은 UI 뿐이다 —
/// 입력창·애니메이션·초안 스트립·스낵바, 그리고 결과(SubmitOutcome)→문구 매핑.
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
    final l = AppLocalizations.of(context)!; // async 이전에 캡처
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
      _showOutcome(l, outcome);
      _offerAmpmCorrection(l, dispatcher.ambiguousTimes, text);
    } catch (e) {
      debugPrint('parse error: $e');
      _snack(l.errorMsg, error: true);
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

  /// 제출 결과 → l10n 문구. 흐름의 의미는 컨트롤러가, 문구는 위젯이 안다.
  void _showOutcome(AppLocalizations l, SubmitOutcome outcome) {
    switch (outcome.kind) {
      case SubmitKind.backendDone:
        _snack(outcome.message ?? l.doneMsg);
      case SubmitKind.backendRejected:
        _snack(outcome.message ?? l.failMsg, error: true);
      case SubmitKind.offlineDone:
        _snack(l.offlineDone);
      case SubmitKind.offlineFallback:
        _snack(l.offlineFallbackDone);
      case SubmitKind.offlineUnavailable:
        _snack(l.offlineFail, error: true);
      case SubmitKind.offlineFallbackFailed:
        _snack(l.errorMsg, error: true);
      case SubmitKind.gateFallback:
        _snack(l.gateFallbackDone);
      case SubmitKind.gateDenied:
        // 에러가 아니라 안내 — 붉은 배경을 쓰지 않는다.
        if (mounted) _snack(gateMessage(context, outcome.gate!));
    }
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

  /// 시각 모호성 3층 — 규칙이 오전/오후를 고른 시각은 "…으로 등록했어요" 와 함께
  /// 반대편으로 뒤집는 원탭 액션을 띄운다. 되묻지 않고 저장했으니 정정 비용은
  /// 한 번의 터치여야 한다. 첫 항목만 다룬다(한 문장에 시각 하나가 보통이고,
  /// 여럿이면 규칙이 애초에 플래그를 붙이지 않는다).
  void _offerAmpmCorrection(
    AppLocalizations l,
    List<AmbiguousTime> ambiguous,
    String inputText,
  ) {
    if (!mounted || ambiguous.isEmpty) return;
    final a = ambiguous.first;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          a.isPm ? l.ampmRegisteredPm(a.hour12) : l.ampmRegisteredAm(a.hour12),
        ),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: a.isPm ? l.ampmToAm : l.ampmToPm,
          onPressed: () => _flipAmpm(l, a, inputText),
        ),
      ),
    );
  }

  Future<void> _flipAmpm(
    AppLocalizations l,
    AmbiguousTime target,
    String inputText,
  ) async {
    try {
      final next = await ref
          .read(ampmCorrectionServiceProvider)
          .flip(target, inputText: inputText);
      if (!mounted) return;
      if (target.kind == 'calendar') invalidateCalendarRelated(ref);
      // 다음 제출부터 배운 선호가 적용되도록 캐시를 버린다.
      ref.invalidate(ampmPreferenceProvider);
      // 영문 로케일은 조사 자리가 비어 있다(빈 문자열).
      final particle = Localizations.localeOf(context).languageCode == 'ko'
          ? josaRoForTime(next.time)
          : '';
      _snack(l.ampmChanged(next.time, particle));
    } catch (e) {
      debugPrint('ampm flip error: $e');
      _snack(l.errorMsg, error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? Colors.red : null),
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
        borderRadius: BorderRadius.circular(28),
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
        borderRadius: BorderRadius.circular(26.6),
        child: BackdropFilter(
          // 입력바가 스크롤 콘텐츠 위에 떠 있어 뒤 내용이 실제로 비쳐 보인다.
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: isLight ? 0.75 : 0.65),
              borderRadius: BorderRadius.circular(26.6),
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

import 'dart:async' show unawaited;
import 'dart:io' show SocketException;
import 'dart:ui' show ImageFilter;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/prewarm_service.dart';
import '../../../core/services/rule_based_offline_llm.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/input_provider.dart';
import '../../goals/widgets/task_confirm_sheet.dart';
import '../../insights/data/interaction_repository.dart';
import '../data/function_dispatcher.dart';

/// 모든 탭 하단 고정 자연어 입력바. /parse 결과를 로컬 DB 와 COACH 흐름에 분배한다.
class BottomInputBar extends ConsumerStatefulWidget {
  const BottomInputBar({super.key, this.contextTab = 'home'});

  final String contextTab;

  /// 백엔드에 '닿지 못한' 실패인가 — 온디바이스로 강등할지 판정한다.
  ///
  /// 강등 대상은 사용자가 손쓸 수 없는 서버·망 사정뿐이다: 연결/타임아웃(Railway
  /// 콜드 웨이크업 포함), 5xx, 인증서(캡티브 포털), 429(한도 소진).
  /// 401·403·400 은 키·계약이 틀린 설정 오류라 조용히 강등하면 원인이 묻히므로
  /// 그대로 에러로 노출한다.
  static bool isBackendUnreachable(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return true;
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        return code >= 500 || code == 429;
      case DioExceptionType.cancel:
        return false;
      case DioExceptionType.unknown:
        // Dio 가 분류하지 못한 것 중 소켓 계열만 망 문제로 본다(그 외는 실버그).
        return e.error is SocketException;
    }
  }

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

  /// 이번 제출의 온디바이스 결과 — 초안 표시와 강등 시 재사용을 겸한다.
  Future<List<Map<String, dynamic>>>? _onDevice;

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
    try {
      // 링크가 아예 없으면 백엔드를 두드릴 이유가 없다(연결 타임아웃 대기 회피).
      if (!await ref.read(connectivityProvider).isConnected()) {
        if (!await _runOfflineChain(text, doneMsg: l.offlineDone)) {
          _snack(l.offlineFail, error: true);
        }
        return;
      }

      // 선행 초안: 백엔드와 **동시에** 온디바이스를 돌린다. 온디바이스가 먼저
      // 도착하면 확정 전 초안을 띄우고(쓰기 없음), 백엔드 응답이 오면 그것으로
      // 대체한다. 늦게 도착하면 아무것도 하지 않으므로 기본 경로를 늦추지 않는다.
      // 부수 효과: 아래 강등 분기가 이 결과를 재사용해 추론을 두 번 돌리지 않는다.
      if (_draftEnabled) _startDraft(text);

      final Map<String, dynamic> result;
      try {
        result = await ref.read(apiServiceProvider).parse(
          text: text,
          contextTab: widget.contextTab,
          mode: 'coach',
        );
      } on DioException catch (e) {
        // 링크가 붙어 있어도 백엔드가 죽어 있거나·깨우는 중이거나·한도를 넘겼으면
        // 사용자 입장에선 오프라인과 다르지 않다. 여기서 강등하지 않으면 모델을
        // 탑재해 두고도 정작 백엔드 장애 때 아무것도 못 한다.
        if (!BottomInputBar.isBackendUnreachable(e)) rethrow;
        debugPrint('parse unreachable(${e.type}) → 온디바이스 강등: $e');
        if (!await _runOfflineChain(text, doneMsg: l.offlineFallbackDone)) {
          _snack(l.errorMsg, error: true);
        }
        return;
      }

      // 백엔드가 응답한(=입력을 소비한) 경우에만 입력창을 비운다.
      _controller.clear();

      if (result['success'] == true) {
        final funcs = (result['functions_called'] as List?) ?? const [];
        final calls =
            funcs.map((f) => Map<String, dynamic>.from(f as Map)).toList();
        await _dispatcher().applyAll(calls);
        // 프리미엄 기능(회고·패턴 분석)의 재료. 기기 안에만 쌓이고, 실패해도
        // 방금 사용자가 한 작업에는 영향이 없다.
        unawaited(_logInteraction(text, calls, source: 'backend'));
        _snack((result['message'] as String?) ?? l.doneMsg);
      } else {
        _snack((result['message'] as String?) ?? l.failMsg, error: true);
      }
    } catch (e) {
      debugPrint('parse error: $e');
      _snack(l.errorMsg, error: true);
    } finally {
      _clearDraft();
      if (mounted) {
        _sparkleCtrl
          ..stop()
          ..reset();
        setState(() => _isLoading = false);
      }
    }
  }

  /// 온디바이스 파싱을 백그라운드로 시작하고, 먼저 끝나면 초안으로 띄운다.
  void _startDraft(String text) {
    final future = ref.read(onDeviceLlmProvider).parse(text, basicOnly: true);
    _onDevice = future;
    future
        .then((funcs) {
          // 이미 백엔드 응답이 와서 로딩이 끝났으면 초안은 의미가 없다(버린다).
          if (!mounted || !_isLoading || funcs.isEmpty) return;
          setState(() => _draft = funcs);
        })
        .catchError((Object e) {
          debugPrint('draft 실패(무해): $e');
        });
  }

  void _clearDraft() {
    _onDevice = null;
    if (_draft != null && mounted) setState(() => _draft = null);
  }

  /// 온디바이스 체인(FunctionGemma → 규칙 파서)으로 처리를 시도한다.
  ///
  /// 호출을 하나라도 얻어 반영했으면 입력창을 비우고 true. 아무것도 못 얻으면
  /// **입력을 그대로 남기고** false — 사용자가 쓴 문장을 잃지 않게 한다(실패했는데
  /// 문장까지 사라지면 다시 타이핑해야 한다).
  Future<bool> _runOfflineChain(String text, {required String doneMsg}) async {
    // 선행 초안이 이미 돌고 있으면 그 결과를 쓴다 — 같은 문장을 두 번 추론하지 않는다.
    var funcs = await (_onDevice ??
        ref.read(onDeviceLlmProvider).parse(text, basicOnly: true));
    if (funcs.isEmpty) {
      funcs = await const RuleBasedOfflineLlm().parse(text, basicOnly: true);
    }
    if (funcs.isEmpty) return false;
    _controller.clear();
    await _dispatcher().applyAll(funcs);
    unawaited(_logInteraction(text, funcs, source: 'on_device'));
    _snack(doneMsg);
    return true;
  }

  /// 상호작용 1건을 로컬에 남긴다(기록 실패는 조용히 무시 — 부산물이다).
  Future<void> _logInteraction(
    String text,
    List<Map<String, dynamic>> calls, {
    required String source,
  }) async {
    await InteractionRepository().logInteraction(
      inputText: text,
      functions: calls,
      contextTab: widget.contextTab,
      source: source,
    );
  }

  /// 함수 실행 규칙은 [FunctionDispatcher] 가 갖는다. 위젯은 UI 조각만 주입한다.
  FunctionDispatcher _dispatcher() {
    final l = AppLocalizations.of(context)!;
    return FunctionDispatcher(
      ref,
      alarmDefaultLabel: l.inputAlarmDefaultLabel,
      confirmTasks: () async {
        if (mounted) await TaskConfirmSheet.show(context);
      },
    );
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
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

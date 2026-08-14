import 'dart:io' show SocketException;
import 'dart:ui' show ImageFilter;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/api_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/function_gemma_llm.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/prewarm_service.dart';
import '../../../core/services/rule_based_offline_llm.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/coach_provider.dart';
import '../../goals/data/template_service.dart';
import '../../goals/widgets/task_confirm_sheet.dart';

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

  @override
  void initState() {
    super.initState();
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
      if (!await ConnectivityService().isConnected()) {
        if (!await _runOfflineChain(text, doneMsg: l.offlineDone)) {
          _snack(l.offlineFail, error: true);
        }
        return;
      }

      final Map<String, dynamic> result;
      try {
        result = await ApiService().parse(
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
        for (final f in funcs) {
          await _applyFunction(
            f['name'] as String,
            Map<String, dynamic>.from(f['arguments'] as Map),
          );
        }
        _snack((result['message'] as String?) ?? l.doneMsg);
      } else {
        _snack((result['message'] as String?) ?? l.failMsg, error: true);
      }
    } catch (e) {
      debugPrint('parse error: $e');
      _snack(l.errorMsg, error: true);
    } finally {
      if (mounted) {
        _sparkleCtrl
          ..stop()
          ..reset();
        setState(() => _isLoading = false);
      }
    }
  }

  /// 온디바이스 체인(FunctionGemma → 규칙 파서)으로 처리를 시도한다.
  ///
  /// 호출을 하나라도 얻어 반영했으면 입력창을 비우고 true. 아무것도 못 얻으면
  /// **입력을 그대로 남기고** false — 사용자가 쓴 문장을 잃지 않게 한다(실패했는데
  /// 문장까지 사라지면 다시 타이핑해야 한다).
  Future<bool> _runOfflineChain(String text, {required String doneMsg}) async {
    var funcs = await FunctionGemmaLlm.instance.parse(text, basicOnly: true);
    if (funcs.isEmpty) {
      funcs = await const RuleBasedOfflineLlm().parse(text, basicOnly: true);
    }
    if (funcs.isEmpty) return false;
    _controller.clear();
    for (final f in funcs) {
      await _applyFunction(
        f['name'] as String,
        Map<String, dynamic>.from(f['arguments'] as Map),
      );
    }
    _snack(doneMsg);
    return true;
  }

  Future<void> _applyFunction(String name, Map<String, dynamic> args) async {
    if (!mounted) return;
    final l = AppLocalizations.of(context)!; // async 이전에 캡처
    switch (name) {
      case 'add_calendar':
        await ref
            .read(calendarRepositoryProvider)
            .insertEvent(
              title: (args['title'] as String?) ?? '',
              date: (args['date'] as String?) ?? todayYmd(),
              time: args['time'] as String?,
              alarmYn: _asInt(args['alarm_yn']),
            );
        invalidateCalendarRelated(ref); // 캘린더 탭 + 홈 '오늘 일정' 카운트
        break;
      case 'add_expense':
        final expenseAmount = _asDouble(args['amount']);
        // LLM 출력은 무검증 신뢰 금지 — amount 를 빠뜨리면 _asDouble(null)==0 이라
        // 0원 행이 저장돼 파이차트·예산이 오염된다(수동 폼·OCR 과 동일 불변식).
        if (expenseAmount <= 0) break;
        final expenseDate = args['date'] as String?;
        await ref
            .read(expensesRepositoryProvider)
            .insertExpense(
              amount: expenseAmount,
              category: args['category'] as String?,
              merchant: args['merchant'] as String?,
              date: expenseDate,
            );
        // 저장한 레코드의 월을 무효화한다 — 지금 기준으로 잡으면 월초에 '어제 5만원
        // 썼어' 를 넣었을 때 지난달 provider 가 갱신되지 않는다.
        invalidateMoneyRelated(
          ref,
          month: _monthOf(expenseDate),
          income: false,
        );
        break;
      case 'add_income':
        final incomeAmount = _asDouble(args['amount']);
        // 지출과 동일 — LLM 이 amount 를 빠뜨린 0원 수입 행을 만들지 않는다.
        if (incomeAmount <= 0) break;
        await ref
            .read(expensesRepositoryProvider)
            .insertIncome(
              amount: incomeAmount,
              category: args['category'] as String?,
              isRecurring: _asInt(args['is_recurring']),
              recurDay: args['recur_day'] == null
                  ? null
                  : _asInt(args['recur_day']),
            );
        // 수입은 date 를 넘기지 않아 리포지토리가 오늘로 기록한다 → 이번 달 무효화.
        invalidateMoneyRelated(ref, expense: false);
        // 저축 목표 자동 반영(단일/우선순위 설정 시). 목표 완료로 XP 도 변할 수 있음.
        if (await ref
            .read(savingServiceProvider)
            .allocateIncome(incomeAmount)) {
          invalidateTaskRelated(ref);
        }
        break;
      case 'create_goal':
        final title = (args['title'] as String?) ?? '';
        final type = (args['type'] as String?) ?? 'project';
        final deadline = args['deadline'] as String?;
        final targetValue = args['target_value'] == null
            ? null
            : _asDouble(args['target_value']);
        final ctrl = ref.read(goalPlanControllerProvider.notifier);
        // 자격증 등 템플릿이 매칭되면 백엔드 없이 즉시 분해(오프라인 가능).
        final template = await TemplateService.instance.match(title);
        if (template != null) {
          ctrl.generateFromTemplate(
            title: title,
            type: type,
            templateKey: template.key,
            tasks: template.tasks,
            deadline: deadline,
            targetValue: targetValue,
          );
        } else {
          await ctrl.generate(
            title: title,
            type: type,
            deadline: deadline,
            targetValue: targetValue,
          );
        }
        if (mounted) await TaskConfirmSheet.show(context);
        ref.invalidate(activeGoalsProvider);
        break;
      case 'complete_task':
        final task = await ref
            .read(tasksRepositoryProvider)
            .completeTaskByHint((args['task_hint'] as String?) ?? '');
        if (task != null) {
          invalidateTaskRelated(ref, goalId: task['goal_id'] as int?);
        }
        break;
      case 'set_alarm':
        await NotificationService.scheduleAlarm(
          id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
          label: (args['label'] as String?) ?? l.inputAlarmDefaultLabel,
          time: (args['time'] as String?) ?? '08:00',
          repeat: args['repeat'] as String?,
        );
        break;
      // check_progress·reschedule_goal·request_clarification 은 상단 메시지/목표 탭에서 처리.
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? Colors.red : null),
    );
  }

  static int _asInt(Object? v) => v == null ? 0 : (v as num).toInt();
  static double _asDouble(Object? v) => v == null ? 0 : (v as num).toDouble();

  /// 'YYYY-MM-DD' → 'YYYY-MM'. 날짜가 없거나 형식이 깨졌으면 null(=이번 달).
  static String? _monthOf(String? date) =>
      (date != null && date.length >= 7) ? date.substring(0, 7) : null;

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
            child: Row(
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
                        icon: const Icon(Icons.arrow_upward_rounded),
                        onPressed: _onSubmit,
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

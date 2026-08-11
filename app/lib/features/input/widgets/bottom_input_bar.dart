import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/api_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/function_gemma_llm.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/prewarm_service.dart';
import '../../../core/services/rule_based_offline_llm.dart';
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

  @override
  ConsumerState<BottomInputBar> createState() => _BottomInputBarState();
}

class _BottomInputBarState extends ConsumerState<BottomInputBar> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // 포커스 = 곧 제출할 신호 → 백엔드 프리웜(콜드 웨이크업 비용 선지불).
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) PrewarmService.ping();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final l = AppLocalizations.of(context)!; // async 이전에 캡처
    setState(() => _isLoading = true);
    try {
      // 오프라인 폴백: FunctionGemma(모델 탑재 시) → 규칙 파서 체이닝.
      if (!await ConnectivityService().isConnected()) {
        _controller.clear();
        var funcs = await FunctionGemmaLlm.instance.parse(
          text,
          basicOnly: true,
        );
        if (funcs.isEmpty) {
          funcs = await const RuleBasedOfflineLlm().parse(
            text,
            basicOnly: true,
          );
        }
        if (funcs.isEmpty) {
          _snack(l.offlineFail, error: true);
        } else {
          for (final f in funcs) {
            await _applyFunction(
              f['name'] as String,
              Map<String, dynamic>.from(f['arguments'] as Map),
            );
          }
          _snack(l.offlineDone);
        }
        return;
      }

      final result = await ApiService().parse(
        text: text,
        contextTab: widget.contextTab,
        mode: 'coach',
      );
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
      if (mounted) setState(() => _isLoading = false);
    }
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
              date: (args['date'] as String?) ?? _today(),
              time: args['time'] as String?,
              alarmYn: _asInt(args['alarm_yn']),
            );
        invalidateCalendarRelated(ref); // 캘린더 탭 + 홈 '오늘 일정' 카운트
        break;
      case 'add_expense':
        await ref
            .read(expensesRepositoryProvider)
            .insertExpense(
              amount: _asDouble(args['amount']),
              category: args['category'] as String?,
              merchant: args['merchant'] as String?,
              date: args['date'] as String?,
            );
        ref.invalidate(expensesProvider(_month()));
        break;
      case 'add_income':
        final incomeAmount = _asDouble(args['amount']);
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
        ref.invalidate(incomesProvider(_month()));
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
  static String _today() => DateTime.now().toIso8601String().substring(0, 10);
  static String _month() => DateTime.now().toIso8601String().substring(0, 7);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Icon(
            Icons.auto_awesome,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context)!.inputHint,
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
    );
  }
}

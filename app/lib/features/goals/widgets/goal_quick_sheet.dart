import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/coach_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/quick/quick_kind_bar.dart';
import '../../../shared/widgets/tile_label.dart';
import '../../expenses/data/quick_amount.dart';
import '../../expenses/data/quick_money_catalog.dart' show quickStepLabel;
import '../data/goal_presets.dart';
import '../data/template_service.dart';
import 'goal_actions.dart';
import 'goal_form.dart';
import 'task_confirm_sheet.dart';
import '../data/coach_models.dart';
import 'plan_conditions.dart';

/// 목표 간편 만들기 시트 — 1단계에서 템플릿(정보처리기사 · TOEIC …)이나 종류(시험·자격증 ·
/// 운동 습관 · 저축 …)를 고르고, 2단계에서 기간·빈도·한 번에·금액을 칩으로 골라 '계획 만들기'를
/// 누른다(일정·가계부 간편 입력과 같은 결).
///
/// 계획은 입력바의 create_goal 과 같은 길이다 — 템플릿이면 기기에서 바로(오프라인 가능), 아니면
/// 서버가 나누고, 확정 시트에서 고른 태스크로 비로소 목표가 생긴다. 계획을 만들지 못하면
/// (오프라인·사용 한도·실패) 시트를 닫지 않고 사유를 알리며, 고른 것을 들고 폼으로 가 계획 없이
/// 만들 수 있다. 기간을 고르지 않으면 마감 없이 둔다 — 기본 기간은 템플릿의 길이뿐이다.
class GoalQuickSheet extends ConsumerStatefulWidget {
  const GoalQuickSheet({super.key, this.showKindBar = true});

  /// 맨 위의 종류 칩 줄(지출·수입·일정·알람·목표)을 보일지. 목표 탭 빈 화면의 '첫 목표
  /// 만들기'처럼 목표를 만들려고 연 곳에서는 감춘다 — 다른 종류 칩이 보이면 이 시트도
  /// 목표 설정인지 헷갈렸다(11-30 사용자 테스트).
  final bool showKindBar;

  /// 시트를 띄운다. 계획이 나오면 시트를 닫고 확정 시트를 띄우며, 확정하면 '… 목표를
  /// 만들었어요'를 알린다. '자세히 입력'·'직접 입력'은 목표 폼을(고른 것을 채워) 띄운다. 맨 위
  /// 칩 줄로 다른 종류를 고르면 시트를 닫고 그 종류를 돌려준다(여는 쪽이 이어서 연다 —
  /// openQuickEntry).
  static Future<QuickSwitch?> show(
    BuildContext context, {
    bool showKindBar = true,
  }) async {
    // 시트가 닫힌 뒤에 쓸 것들은 미리 잡아 둔다.
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final l = AppLocalizations.of(context)!;
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => GoalQuickSheet(showKindBar: showKindBar),
    );
    if (result is QuickSwitch) return result;
    if (!context.mounted) return null;
    if (result is _Planned) {
      final plan = container.read(goalPlanControllerProvider.notifier);
      final before = plan.confirmedCount;
      await TaskConfirmSheet.show(context);
      if (plan.confirmedCount > before) {
        // 확정은 goals 와 tasks 를 함께 만든다 — 목록·밀림 배너·XP·홈 위젯까지.
        invalidateTaskRelatedIn(container);
        final goalId = plan.lastConfirmedGoalId;
        if (goalId != null) {
          showGoalCreatedSnack(
            messenger,
            container,
            l,
            goalId: goalId,
            title: result.title,
          );
        } else {
          showAppSnack(messenger, l.goalQuickCreated(result.title));
        }
      }
    } else if (result is _Draft) {
      await GoalFormSheet.show(
        context,
        initialTitle: result.title,
        initialType: result.type,
        initialDeadline: result.deadline,
        initialTarget: result.target,
      );
    }
    return null;
  }

  @override
  ConsumerState<GoalQuickSheet> createState() => _GoalQuickSheetState();
}

/// 계획이 나왔다 — 확정 시트로. [title] 은 만든 뒤 알릴 이름.
class _Planned {
  const _Planned(this.title);

  final String title;
}

/// 목표 폼으로 넘기는, 지금까지 고른 것(1단계에서는 빈 폼).
class _Draft {
  const _Draft({this.title, this.type, this.deadline, this.target});

  final String? title;
  final String? type;
  final DateTime? deadline;
  final double? target;
}

class _GoalQuickSheetState extends ConsumerState<GoalQuickSheet> {
  /// 고른 템플릿 또는 종류(둘 중 하나). 뒤로 가도 남겨 둔다 — 같은 타일을 다시 누르면 고른
  /// 칩도 그대로다.
  GoalTemplate? _template;
  GoalPresetKind? _kind;

  /// 2단계(칩 고르기)에 있다.
  bool _choosing = false;

  DateTime? _deadline;
  int? _score;
  HabitFrequency? _frequency;
  HabitAmount? _amount;
  SavingPurpose? _purpose;
  int _target = 0;

  /// '금액 고르기'(더하기 버튼)가 열려 있다.
  bool _customAmount = false;

  final _title = TextEditingController();

  /// 제목 칸을 손으로 고쳤다 — 칩이 바뀌어도 덮어쓰지 않는다(비우면 다시 칩을 따른다).
  bool _titleEdited = false;

  bool _planning = false;
  String? _error;

  /// [_error] 가 오류가 아니라 안내다(오프라인·사용 한도) — 오류 색을 쓰지 않는다.
  bool _errorIsNotice = false;

  DateTime get _today => ref.read(currentDayProvider);

  bool get _korean => Localizations.localeOf(context).languageCode == 'ko';

  GoalPreset get _preset => GoalPreset(
    template: _template,
    kind: _kind,
    deadline: _deadline,
    score: _score,
    frequency: _frequency,
    amount: _amount,
    purpose: _purpose,
    target: _target,
  );

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  // ── 고르기 ────────────────────────────────────────────

  void _pickTemplate(GoalTemplate t) => setState(() {
    if (_template?.key != t.key) {
      _reset();
      _template = t;
      // 템플릿은 제 커리큘럼 길이가 기본 기간이다(그 칩이 켜진 채 보인다).
      _deadline = deadlineAfterWeeks(_today, t.weeks);
    }
    _choosing = true;
    _syncTitle();
  });

  void _pickKind(GoalPresetKind k) => setState(() {
    if (_kind != k) {
      _reset();
      _kind = k;
    }
    _choosing = true;
    _syncTitle();
  });

  void _reset() {
    _template = null;
    _kind = null;
    _deadline = null;
    _score = null;
    _frequency = null;
    _amount = null;
    _purpose = null;
    _target = 0;
    _customAmount = false;
    _titleEdited = false;
    _error = null;
  }

  /// 1단계로 — 고른 것은 남겨 둔다.
  void _back() => setState(() {
    _choosing = false;
    _error = null;
  });

  /// 칩을 바꾼다 — 제목 칸을 손으로 고치지 않았으면 제목도 따라간다.
  void _set(VoidCallback change) => setState(() {
    change();
    _error = null;
    _syncTitle();
  });

  void _syncTitle() {
    if (_titleEdited || (_template == null && _kind == null)) return;
    _title.text = _preset.title(AppLocalizations.of(context)!, korean: _korean);
  }

  /// 저장할 제목 — 칸이 비었으면 칩으로 지은 제목(제목은 꼭 치지 않아도 된다).
  String _effectiveTitle() {
    final typed = _title.text.trim();
    if (typed.isNotEmpty) return typed;
    return _preset.title(AppLocalizations.of(context)!, korean: _korean);
  }

  _Draft _draft() {
    final preset = _preset;
    return _Draft(
      title: _effectiveTitle(),
      type: preset.type,
      deadline: _deadline,
      target: preset.targetValue,
    );
  }

  Future<void> _pickDate() async {
    final today = _today;
    final first = DateTime(today.year, today.month, today.day + 1);
    final current = _deadline;
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: current != null && !current.isBefore(first)
          ? current
          : first,
      firstDate: first,
      lastDate: DateTime(today.year + 5, today.month, today.day),
    );
    if (picked != null && mounted) _set(() => _deadline = picked);
  }

  // ── 계획 만들기 ────────────────────────────────────────

  Future<void> _makePlan() async {
    final preset = _preset;
    if (_planning || !preset.ready) return;
    final l = AppLocalizations.of(context)!;
    final title = _effectiveTitle();
    final container = ProviderScope.containerOf(context, listen: false);
    final plan = container.read(goalPlanControllerProvider.notifier);
    FocusScope.of(context).unfocus();
    // 할 일을 나누기 전에 기간(시작·마감)·하루 시간·요일을 먼저 묻는다(11-26). 고른 기간이
    // 마감으로 미리 채워진다. 닫으면 이 시트로 돌아온다.
    final conditions = await PlanConditionsSheet.show(
      context,
      title: title,
      initial: PlanConditions(deadline: preset.deadlineKey),
    );
    if (conditions == null || !mounted) return;
    setState(() {
      _planning = true;
      _error = null;
    });
    try {
      // 링크가 아예 없으면 서버를 두드리지 않는다(입력바와 같은 규칙). 템플릿은 기기에서 나눈다.
      if (preset.template == null && !await _online(container)) {
        _fail(l.goalQuickOffline, notice: true);
        return;
      }
      await plan.plan(
        title: title,
        type: preset.type,
        template: preset.template,
        deadline: conditions.deadline,
        targetValue: preset.targetValue,
        frequency: preset.frequencyKey,
        preferences: conditions.preferences,
      );
    } catch (e) {
      debugPrint('goal quick plan failed: $e');
      _fail(l.errorMsg);
      return;
    }
    if (!mounted) return;
    // 나누지 못했으면(사용 한도·실패) 확정 시트와 같은 문구로 알리고 시트는 그대로 둔다.
    final state = container.read(goalPlanControllerProvider);
    final failure = goalPlanErrorText(context, state);
    if (failure != null) {
      _fail(failure, notice: state.gate != null);
      return;
    }
    Navigator.of(context).pop(_Planned(title));
  }

  void _fail(String message, {bool notice = false}) {
    if (!mounted) return;
    setState(() {
      _planning = false;
      _error = message;
      _errorIsNotice = notice;
    });
  }

  /// 망에 붙어 있는가 — 모르면 서버에 맡긴다(닿지 못하면 실패 문구가 뜬다).
  static Future<bool> _online(ProviderContainer container) async {
    try {
      return await container.read(connectivityProvider).isConnected();
    } catch (e) {
      debugPrint('connectivity check failed: $e');
      return true;
    }
  }

  // ── 화면 ──────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _choosing ? _chipStep(context) : _tileStep(context),
    );
  }

  Widget _tileStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final templates = ref.watch(goalTemplatesProvider);
    final bundled = templates.valueOrNull ?? const <GoalTemplate>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 좁은 폭·큰 글자에서는 버튼이 제목 아래 줄로 내려간다.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              Text(
                keepAll(l.goalQuickTitle),
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(const _Draft()),
                child: Text(l.quickDetailEntry),
              ),
            ],
          ),
          if (widget.showKindBar) ...[
            const SizedBox(height: 8),
            const QuickKindBar(current: QuickEntryKind.goal),
          ],
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: templates.isLoading
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        // 휴대폰 폭은 4칸, 좁거나 글자가 크면 3칸.
                        final scale =
                            MediaQuery.textScalerOf(context).scale(14) / 14;
                        final cols =
                            constraints.maxWidth / 4 >= 72 && scale <= 1.35
                            ? 4
                            : 3;
                        final w = (constraints.maxWidth / cols).floorToDouble();
                        return Wrap(
                          runSpacing: 12,
                          children: [
                            for (final t in bundled)
                              SizedBox(
                                width: w,
                                child: _GoalTile(
                                  icon: goalTemplateIcon(t),
                                  label: t.label,
                                  onTap: () => _pickTemplate(t),
                                ),
                              ),
                            for (final k in GoalPresetKind.values)
                              SizedBox(
                                width: w,
                                child: _GoalTile(
                                  icon: k.icon,
                                  label: k.label(l),
                                  onTap: () => _pickKind(k),
                                ),
                              ),
                            SizedBox(
                              width: w,
                              child: _GoalTile(
                                icon: Icons.keyboard_rounded,
                                label: l.goalQuickManual,
                                onTap: () =>
                                    Navigator.of(context).pop(const _Draft()),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();
    final korean = _korean;
    final preset = _preset;
    final template = _template;
    final kind = _kind;
    final icon = template != null ? goalTemplateIcon(template) : kind!.icon;
    final name = template != null ? template.label : kind!.label(l);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      // 계획을 기다리는 동안은 칩을 바꾸지 못한다(나온 계획이 고른 것과 어긋나지 않게).
      child: IgnorePointer(
        ignoring: _planning,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: l.goalQuickBack,
                      onPressed: _back,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Icon(icon, color: scheme.primary, size: 22),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 8),
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(_draft()),
                    child: Text(l.quickDetailEntry),
                  ),
                ),
              ],
            ),
            // 고른 기간 한 줄('4주 · 11월 20일까지') — 칩을 누를 때마다 바뀐다.
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Text(
                keepAll(_summary(l, locale)),
                style: tt.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    TextField(
                      controller: _title,
                      textInputAction: TextInputAction.done,
                      onChanged: (v) => _titleEdited = v.trim().isNotEmpty,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: l.goalQuickTitleLabel,
                        hintText: preset.title(l, korean: korean),
                        prefixIcon: const Icon(Icons.flag_outlined),
                      ),
                    ),
                    if (template?.key == toeicTemplateKey) ...[
                      const SizedBox(height: 16),
                      _scoreRow(l),
                    ],
                    if (kind != null && kind.isHabit) ...[
                      const SizedBox(height: 16),
                      _frequencyRow(l),
                      const SizedBox(height: 16),
                      _amountRow(l, kind),
                    ],
                    if (kind == GoalPresetKind.saving) ...[
                      const SizedBox(height: 16),
                      _purposeRow(l),
                      const SizedBox(height: 16),
                      _targetRow(l, korean),
                    ],
                    const SizedBox(height: 16),
                    _periodRow(l, locale),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      keepAll(_error!),
                      style: tt.bodySmall?.copyWith(
                        color: _errorIsNotice
                            ? scheme.onSurfaceVariant
                            : scheme.error,
                      ),
                    ),
                    // 계획 없이도 만들 수 있다 — 고른 것을 채운 폼으로.
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(_draft()),
                      child: Text(l.goalQuickWithoutPlan),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                ),
                onPressed: preset.ready && !_planning ? _makePlan : null,
                child: _planning
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              keepAll(l.goalQuickPlanning),
                              style: AppType.size(
                                tt.titleMedium,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        keepAll(
                          preset.ready
                              ? l.goalQuickMakePlan
                              : l.goalQuickNeedAmount,
                        ),
                        textAlign: TextAlign.center,
                        style: AppType.size(
                          tt.titleMedium,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _summary(AppLocalizations l, String locale) {
    final d = _deadline;
    if (d == null) return l.deadlineNone;
    return l.goalQuickPeriod(
      goalWeeksUntil(_today, d),
      DateFormat.MMMd(locale).format(d),
    );
  }

  /// 칩 묶음 하나 — 위에 이름, 아래에 칩(좁으면 다음 줄로).
  Widget _labeled(String label, List<Widget> chips) {
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tt.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: chips),
      ],
    );
  }

  /// 2주 · 4주 · 8주 · 12주(템플릿이면 그 길이도) · 날짜 고르기 — 고른 날이 칩에 없으면 그
  /// 날짜가 보인다. 켜진 칩을 다시 누르면 마감 없이.
  Widget _periodRow(AppLocalizations l, String locale) {
    final today = ref.watch(currentDayProvider);
    final deadline = _deadline;
    final weeks = goalWeeksFor(_template);
    bool on(int w) =>
        deadline != null && _sameDay(deadline, deadlineAfterWeeks(today, w));
    final onChip = weeks.any(on);
    return _labeled(l.goalQuickPeriodLabel, [
      for (final w in weeks)
        ChoiceChip(
          label: Text(l.goalWeeks(w)),
          selected: on(w),
          onSelected: (v) =>
              _set(() => _deadline = v ? deadlineAfterWeeks(today, w) : null),
        ),
      ChoiceChip(
        avatar: const Icon(Icons.event_rounded, size: 18),
        label: Text(
          deadline == null || onChip
              ? l.quickEventPickDate
              : DateFormat.MMMd(locale).format(deadline),
        ),
        selected: deadline != null && !onChip,
        onSelected: (_) => _pickDate(),
      ),
    ]);
  }

  Widget _scoreRow(AppLocalizations l) => _labeled(l.goalQuickScoreLabel, [
    for (final s in toeicScores)
      ChoiceChip(
        label: Text(l.goalScore(s)),
        selected: _score == s,
        onSelected: (v) => _set(() => _score = v ? s : null),
      ),
  ]);

  Widget _frequencyRow(AppLocalizations l) => _labeled(l.goalQuickFreqLabel, [
    for (final f in HabitFrequency.values)
      ChoiceChip(
        label: Text(f.chip(l)),
        selected: _frequency == f,
        onSelected: (v) => _set(() => _frequency = v ? f : null),
      ),
  ]);

  Widget _amountRow(AppLocalizations l, GoalPresetKind kind) =>
      _labeled(l.goalQuickAmountLabel, [
        for (final a in habitAmountsFor(kind))
          ChoiceChip(
            label: Text(a.label(l)),
            selected: _amount == a,
            onSelected: (v) => _set(() => _amount = v ? a : null),
          ),
      ]);

  Widget _purposeRow(AppLocalizations l) => _labeled(l.goalQuickPurposeLabel, [
    for (final p in SavingPurpose.values)
      ChoiceChip(
        label: Text(p.chip(l)),
        selected: _purpose == p,
        onSelected: (v) => _set(() => _purpose = v ? p : null),
      ),
  ]);

  /// 목표 금액 — 칩으로 바로, 또는 '금액 고르기'를 열어 +1만 · +10만 · +100만으로 쌓는다.
  /// 칩에 없는 금액이면 '금액 고르기' 칩이 그 금액으로 켜져 보인다.
  Widget _targetRow(AppLocalizations l, bool korean) {
    final custom = _target > 0 && !savingTargets.contains(_target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _labeled(l.targetAmount, [
          for (final t in savingTargets)
            ChoiceChip(
              label: Text(goalWonLabel(l, t, korean: korean)),
              selected: !_customAmount && _target == t,
              onSelected: (v) => _set(() {
                _customAmount = false;
                _target = v ? t : 0;
              }),
            ),
          ChoiceChip(
            avatar: const Icon(Icons.tune_rounded, size: 18),
            label: Text(
              custom
                  ? goalWonLabel(l, _target, korean: korean)
                  : l.goalQuickPickAmount,
            ),
            selected: _customAmount || custom,
            onSelected: (_) => _set(() => _customAmount = !_customAmount),
          ),
        ]),
        if (_customAmount) _amountSteps(l, korean),
      ],
    );
  }

  Widget _amountSteps(AppLocalizations l, bool korean) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final shown = goalWonLabel(l, _target, korean: korean);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: l.quickAmountLabel(shown),
                  excludeSemantics: true,
                  child: Text(
                    shown,
                    style: tt.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l.quickClearAmount,
                icon: const Icon(Icons.backspace_outlined),
                onPressed: _target > 0 ? () => _set(() => _target = 0) : null,
              ),
            ],
          ),
          const SizedBox(height: 4),
          // 글자가 커서 한 버튼만 줄어 그려져도 세 버튼의 높이는 같게.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < savingSteps.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),
                      onPressed: () => _set(
                        () =>
                            _target = QuickAmount.add(_target, savingSteps[i]),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          quickStepLabel(savingSteps[i], korean: korean),
                          semanticsLabel: l.quickAddAmount(
                            l.amountWon(savingSteps[i]),
                          ),
                          maxLines: 1,
                          softWrap: false,
                          style: AppType.size(
                            tt.titleMedium,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 1단계 타일 — 동그란 아이콘 + 이름. 타일 전체가 버튼이다(일정·가계부 간편 입력과 같은 모양).
class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surfaceContainerHighest,
                ),
                child: Icon(icon, size: 28, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              TileLabel(
                label,
                style: tt.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

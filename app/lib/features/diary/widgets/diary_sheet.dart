import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/input_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../input/data/function_dispatcher.dart';
import '../../input/data/input_evidence.dart';
import '../../input/widgets/ampm_correction_snack.dart';
import '../../input/widgets/evidence_sheet.dart';
import '../data/diary_plan.dart';

/// 하루 한 줄 일기 — 한 문장을 적으면 지출·끝낸 할 일·일정·기분으로 나눠 보여 주고,
/// 고른 것만 기록한다. 일기 원문은 기기의 상호작용 기록에만 남는다.
class DiarySheet extends ConsumerStatefulWidget {
  const DiarySheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const DiarySheet(),
  );

  @override
  ConsumerState<DiarySheet> createState() => _DiarySheetState();
}

class _DiarySheetState extends ConsumerState<DiarySheet> {
  final _controller = TextEditingController();
  DiaryPlan? _plan;
  List<bool> _picked = const [];
  bool _busy = false;
  String? _error;

  /// 정리한 문장. 정리 뒤 문장을 고치면 목록이 낡는다 — 다시 정리하기 전엔 기록 못 한다.
  String? _analyzedText;
  bool _stale = false;

  static const _moodEmojis = ['😞', '🙁', '😐', '🙂', '😄'];

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onEdited);
  }

  void _onEdited() {
    final stale = _plan != null && _controller.text.trim() != _analyzedText;
    if (stale != _stale) setState(() => _stale = stale);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final l = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = ref.read(apiServiceProvider);
      final tasks = ref.read(tasksRepositoryProvider);
      final plan = await analyzeDiary(
        text,
        online: await ref.read(connectivityProvider).isConnected(),
        serverParse: (t) =>
            api.parse(text: t, contextTab: 'home', mode: 'diary'),
        matchTask: (hint) async =>
            (await tasks.findOpenTaskByHint(hint))?['title'] as String?,
        rules: ref.read(ruleBasedOfflineLlmProvider),
      );
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _analyzedText = text;
        _stale = false;
        _picked = List.filled(plan.items.length, true);
        if (plan.items.isEmpty) _error = l.diaryNothingFound;
      });
    } catch (e) {
      debugPrint('diary analyze failed: $e');
      if (mounted) setState(() => _error = l.diaryFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    // 저장 중 다시 누르면 같은 기록이 두 번 들어가고 시트 아래 화면까지 닫힌다.
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _apply();
    } catch (e) {
      debugPrint('diary save failed: $e');
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context)!.errorMsg);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final plan = _plan!;
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final picked = [
      for (var i = 0; i < _picked.length; i++)
        if (_picked[i]) i,
    ];
    final container = ProviderScope.containerOf(context, listen: false);
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final inputText = _controller.text.trim();
    final calls = plan.pick(picked);
    final interactions = ref.read(interactionRepositoryProvider);
    // 정정 직후·첫 저장에도 최신 학습값을 쓴다(입력바와 같은 규칙).
    final ampm = await learnedAmpmPreference(ref);
    if (!mounted) return;
    final dispatcher = FunctionDispatcher(
      ref,
      alarmDefaultLabel: l.inputAlarmDefaultLabel,
      allowedFunctions: const {
        'add_expense',
        'add_income',
        'complete_task',
        'add_calendar',
        'record_mood',
      },
      ampmPreference: ampm,
    );
    await dispatcher.applyAll(calls);
    // 일기 원문은 기기 안의 상호작용 기록에만(회고 리포트의 재료).
    await interactions.logInteraction(
      inputText: inputText,
      functions: calls,
      contextTab: 'home',
      source: plan.source == DiarySource.online ? 'diary' : 'diary_on_device',
    );
    // 근거 보기 — 일기 시트는 곧 닫히므로 내비게이터의 오버레이(시트 아래 화면)에서 연다.
    final evidence = buildInputEvidence(
      text: inputText,
      origin: plan.source == DiarySource.online
          ? EvidenceOrigin.server
          : EvidenceOrigin.deviceRules,
      calls: dispatcher.batchCalls,
      applied: dispatcher.applied,
      appliedFrom: dispatcher.appliedFrom,
      notes: plan.notes,
    );
    final VoidCallback? openEvidence = evidence.isEmpty
        ? null
        : () {
            final host = navigator.overlay?.context;
            if (host != null && host.mounted) {
              showEvidenceSheet(host, evidence);
            }
          };
    // 저장 중 사용자가 시트를 내렸으면 닫지 않는다 — 아래 화면이 대신 닫힌다.
    if (mounted) navigator.pop();
    // 일정 시각을 오전/오후 규칙으로 고른 경우 입력바와 같은 원탭 정정('내일 9시').
    // 저장 안내를 띄웠다가 바로 걷지 않게, 그때는 정정 스낵바가 저장 안내를 본문으로 쓴다.
    if (dispatcher.ambiguousTimes.isEmpty) {
      showAppSnack(
        messenger,
        l.diarySaved(calls.length),
        detailsLabel: openEvidence == null ? null : l.evOpen,
        onDetails: openEvidence,
      );
    } else {
      // 일기 문장에는 시각이 여럿일 수 있어 어느 시각을 골랐는지 둘째 줄로 밝힌다.
      final a = dispatcher.ambiguousTimes.first;
      final which = a.isPm
          ? l.ampmRegisteredPm(a.hour12)
          : l.ampmRegisteredAm(a.hour12);
      showAmpmCorrection(
        messenger: messenger,
        container: container,
        l: l,
        korean: korean,
        ambiguous: dispatcher.ambiguousTimes,
        inputText: inputText,
        message: '${l.diarySaved(calls.length)}\n$which',
        onDetails: openEvidence,
      );
    }
  }

  (IconData, String) _kind(AppLocalizations l, DiaryKind k) => switch (k) {
    DiaryKind.expense => (Icons.payments_outlined, l.diaryKindExpense),
    DiaryKind.income => (Icons.savings_outlined, l.diaryKindIncome),
    DiaryKind.task => (Icons.task_alt, l.diaryKindTask),
    DiaryKind.event => (Icons.event, l.diaryKindEvent),
    DiaryKind.mood => (Icons.mood, l.diaryKindMood),
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final plan = _plan;
    final count = _picked.where((p) => p).length;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(l.diaryTitle, style: text.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  enabled: !_busy,
                  // 다른 입력칸처럼 테마의 채운 모양(inputDecorationTheme)을 따른다.
                  decoration: InputDecoration(hintText: l.diaryHint),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    keepAll(_error!),
                    style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (plan != null && plan.items.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    keepAll(
                      plan.source == DiarySource.online
                          ? l.diaryFoundOnline
                          : l.diaryFoundOffline,
                    ),
                    style: text.bodySmall,
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: plan.items.length,
                    itemBuilder: (_, i) {
                      final it = plan.items[i];
                      final (icon, kind) = _kind(l, it.kind);
                      final title = it.kind == DiaryKind.mood
                          ? _moodEmojis[int.parse(it.label) - 1]
                          : it.label;
                      return CheckboxListTile(
                        value: _picked[i],
                        onChanged: _stale
                            ? null
                            : (v) => setState(() => _picked[i] = v ?? false),
                        secondary: Icon(icon),
                        title: Text(title),
                        subtitle: Text(
                          [
                            kind,
                            if (it.detail != null && it.detail!.isNotEmpty)
                              it.detail!,
                          ].join(' · '),
                        ),
                      );
                    },
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: _busy
                    ? const Center(child: CircularProgressIndicator())
                    // 문장을 고쳤으면 낡은 목록을 기록하지 않고 다시 정리하게 한다.
                    : plan == null || plan.items.isEmpty || _stale
                    ? FilledButton(
                        onPressed: _analyze,
                        child: Text(l.diaryAnalyze),
                      )
                    : FilledButton(
                        onPressed: count == 0 ? null : _save,
                        child: Text(l.diarySave(count)),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

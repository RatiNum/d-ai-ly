import 'package:flutter/material.dart';

import 'package:intl/intl.dart' show NumberFormat;

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/chat_plan.dart';
import '../data/chat_transcript.dart';

/// 대화에서 찾은 기록 — 저장할 것을 고른다(기본 전부 선택).
///
/// 후보마다 근거가 된 메시지(누가 무엇이라고 했는지)와 앱의 검증이 한 일(날짜를 어느 날
/// 기준으로 계산했는지, 지운 시각, 나눈 몫)을 함께 보여 준다. 대화에 날짜 구분선이 없으면
/// 기준 날짜를 바꿀 수 있고, 바꾸면 [replan] 으로 날짜를 다시 계산한다(서버를 다시 부르지
/// 않는다). 시트는 고른 호출만 돌려주고, 저장은 호출부가 한다.
class ChatPreviewSheet extends StatefulWidget {
  const ChatPreviewSheet({
    super.key,
    required this.transcript,
    required this.replan,
    required this.baseDay,
    this.findExisting,
  });

  final ChatTranscript transcript;
  final ChatPlan Function(String baseDay) replan;
  final String baseDay;

  /// 이미 저장된 기록과 겹치는 후보 번호(같은 대화를 다시 넣었을 때). 그 후보는
  /// '이미 있어요'로 두고 선택을 푼다. null 이면 보지 않는다.
  final Future<Set<int>> Function(ChatPlan plan)? findExisting;

  static Future<List<Map<String, dynamic>>?> show(
    BuildContext context, {
    required ChatTranscript transcript,
    required ChatPlan Function(String baseDay) replan,
    required String baseDay,
    Future<Set<int>> Function(ChatPlan plan)? findExisting,
  }) => showModalBottomSheet<List<Map<String, dynamic>>>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ChatPreviewSheet(
      transcript: transcript,
      replan: replan,
      baseDay: baseDay,
      findExisting: findExisting,
    ),
  );

  @override
  State<ChatPreviewSheet> createState() => _ChatPreviewSheetState();
}

class _ChatPreviewSheetState extends State<ChatPreviewSheet> {
  late String _baseDay = widget.baseDay;
  late ChatPlan _plan = widget.replan(_baseDay);
  late List<bool> _picked = List.filled(_plan.items.length, true);
  Set<int> _existing = const {};

  @override
  void initState() {
    super.initState();
    _checkExisting();
  }

  Future<void> _checkExisting() async {
    final find = widget.findExisting;
    if (find == null) return;
    final plan = _plan;
    Set<int> found;
    try {
      found = await find(plan);
    } catch (e) {
      debugPrint('chat existing check skipped: $e');
      return;
    }
    // 그사이 기준 날짜를 바꿨으면 버린다(새 계획으로 다시 본다).
    if (!mounted || !identical(plan, _plan)) return;
    setState(() {
      _existing = found;
      for (final i in found) {
        if (i < _picked.length) _picked[i] = false;
      }
    });
  }

  String _won(int v) => AppLocalizations.of(context)!.amountWon(v);

  String _md(String ymd) =>
      ymd.replaceFirst(RegExp(r'^\d{4}-'), '').replaceAll('-', '/');

  Future<void> _changeBase() async {
    final p = _baseDay.split('-').map(int.parse).toList();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(p[0], p[1], p[2]),
      firstDate: DateTime(p[0] - 1),
      lastDate: DateTime(p[0] + 1, 12, 31),
    );
    if (picked == null || !mounted) return;
    final day =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    setState(() {
      _baseDay = day;
      _plan = widget.replan(day);
      _picked = List.filled(_plan.items.length, true);
      _existing = const {};
    });
    _checkExisting();
  }

  String _when(AppLocalizations l, ChatPlanItem e) {
    final day = _md(e.date);
    return switch (e.kind) {
      ChatItemKind.event => '$day ${e.time ?? l.calAllDay}',
      _ => '$day · ${_won(e.amount ?? 0)}',
    };
  }

  String _note(AppLocalizations l, ChatNote n) => switch (n.kind) {
    ChatNoteKind.dateFromPhrase => l.chatNoteDateFromPhrase(n.a!, _md(n.b!)),
    ChatNoteKind.dateIsMessageDay => l.chatNoteDateIsMessageDay(_md(n.b!)),
    ChatNoteKind.baseDayAssumed => '',
    ChatNoteKind.dateFromModel => l.chatNoteDateFromModel(n.a!),
    ChatNoteKind.timeRemoved => l.chatNoteTimeRemoved(n.a!),
    ChatNoteKind.shareComputed => l.chatNoteShare(
      NumberFormat.decimalPattern(
        Localizations.localeOf(context).toString(),
      ).format(int.parse(n.a!)),
      n.b!,
    ),
  };

  String _speaker(AppLocalizations l, ChatMessage m) => switch (m.speaker) {
    ChatSpeaker.me => l.chatSpeakerMe,
    _ => m.name ?? l.chatSpeakerOther,
  };

  IconData _icon(ChatItemKind k) => switch (k) {
    ChatItemKind.event => Icons.event_rounded,
    ChatItemKind.expense => Icons.payments_outlined,
    ChatItemKind.income => Icons.savings_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final count = _picked.where((p) => p).length;
    final dropped = _plan.droppedAmount + _plan.droppedDate;
    return SafeArea(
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
              child: Text(l.chatPreviewTitle, style: text.titleMedium),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(keepAll(l.chatPreviewHint), style: text.bodySmall),
            ),
            if (_existing.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  keepAll(l.chatAlreadyHint(_existing.length)),
                  style: text.bodySmall,
                ),
              ),
            if (widget.transcript.trimmed > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  keepAll(l.chatTrimmed(widget.transcript.trimmed)),
                  style: text.bodySmall,
                ),
              ),
            if (!widget.transcript.hasDays)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        keepAll(l.chatBaseDay(_md(_baseDay))),
                        style: text.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _changeBase,
                      child: Text(l.chatBaseDayChange),
                    ),
                  ],
                ),
              ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _plan.items.length,
                itemBuilder: (_, i) {
                  final e = _plan.items[i];
                  final notes = [
                    for (final n in e.notes) _note(l, n),
                  ].where((s) => s.isNotEmpty);
                  return CheckboxListTile(
                    value: _picked[i],
                    onChanged: (v) => setState(() => _picked[i] = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    secondary: Icon(_icon(e.kind), color: scheme.primary),
                    title: Text(e.title),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_when(l, e)),
                        if (_existing.contains(i))
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 14,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  l.chatAlreadySaved,
                                  style: text.bodySmall?.copyWith(
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final idx in e.evidence)
                          if (widget.transcript.at(idx) case final m?)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '${_speaker(l, m)}: ${m.text.replaceAll('\n', ' ')}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodySmall?.copyWith(
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                        for (final n in notes)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.fact_check_outlined,
                                  size: 14,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    keepAll(n),
                                    style: text.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (dropped > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text(
                  keepAll(l.chatDropped(dropped)),
                  style: text.bodySmall,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: count == 0
                    ? null
                    : () => Navigator.of(context).pop(
                        _plan.pick([
                          for (var i = 0; i < _picked.length; i++)
                            if (_picked[i]) i,
                        ]),
                      ),
                child: Text(l.chatSave(count)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 붙여 넣은 대화에 이름이 여럿인데 누가 나인지 모를 때 — 이름 하나를 고른다.
/// null 은 닫음, '' 는 '나는 대화에 없어요'.
Future<String?> pickChatMe(BuildContext context, List<String> names) =>
    showModalBottomSheet<String>(
      context: context,
      useRootNavigator: false,
      showDragHandle: true,
      builder: (ctx) {
        final l = AppLocalizations.of(ctx)!;
        final text = Theme.of(ctx).textTheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.chatWhoTitle, style: text.titleMedium),
                const SizedBox(height: 4),
                Text(keepAll(l.chatWhoHint), style: text.bodySmall),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final n in names)
                      ActionChip(
                        label: Text(n),
                        onPressed: () => Navigator.of(ctx).pop(n),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(''),
                    child: Text(l.chatWhoNone),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

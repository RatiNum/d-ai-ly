import 'package:flutter/material.dart';

import '../../../core/services/verification_note.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../../insights/patterns/event_duration.dart' show formatEventLength;
import '../data/input_evidence.dart';
import '../data/input_result_summary.dart';
import '../data/user_notes.dart';

/// 근거 보기 시트 — "어떻게 이해했나요".
///
/// 원문에 값을 만든 말을 긋고(색 + 밑줄 모양 — 색만으로 가르지 않는다), 저장한 것마다
/// 칸의 값과 그 출처를, 그리고 문장에 맞춰 바로잡은 것을 보여 준다. 누르기만으로
/// 다 읽힌다(마우스 오버·오른쪽 클릭 없음). 320dp·글자 200%에서도 넘치지 않게 칸은
/// 가로로 늘어놓지 않고 위아래로 쌓는다.
///
/// 11-26: 언어 모델·앱 검증 같은 안쪽 구조 설명(첫 줄 소개, 읽은 경로)은 사용자에게 쓸모가
/// 없어 뺐다. 대신 맨 아래에 '다르게 이해했다면 알려 주세요' 입력칸을 두어 사용자가 자기
/// 습관이나 맞는 해석을 말로 알려 주면, 기억해 두고 다음 입력부터 반영한다([UserNotes]).
/// [onTeach] 가 있으면(입력바에서 연 경우) 그 말로 방금 기록도 바로잡는다.
Future<void> showEvidenceSheet(
  BuildContext context,
  InputEvidence evidence, {
  Future<void> Function(String note)? onTeach,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => EvidenceSheet(evidence: evidence, onTeach: onTeach),
);

class EvidenceSheet extends StatelessWidget {
  const EvidenceSheet({super.key, required this.evidence, this.onTeach});

  final InputEvidence evidence;

  /// 알려 준 말로 방금 기록을 바로잡는다(기억하는 것도 이쪽이 한다). 없으면 기억만 한다.
  final Future<void> Function(String note)? onTeach;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final fmt = _Fmt(l, korean: korean, now: evidence.now);
    final photo = evidence.origin == EvidenceOrigin.photo;
    final kinds = {for (final s in evidence.spans) s.kind};
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(l.evTitle, style: text.titleLarge),
            ),
            const SizedBox(height: 16),
            _Section(photo ? l.evSentencePhoto : l.evSentence),
            _SentenceCard(evidence: evidence, scrollable: photo),
            if (kinds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final k in EvidenceSpanKind.values)
                    if (kinds.contains(k)) _LegendItem(kind: k),
                ],
              ),
            ],
            const SizedBox(height: 20),
            _Section(l.evSaved),
            if (evidence.rows.isEmpty)
              Text(l.evNothingSaved, style: text.bodyMedium)
            else
              for (final r in evidence.rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _RecordCard(row: r, fmt: fmt),
                ),
            const SizedBox(height: 12),
            _Section(l.evChanges),
            if (evidence.changes.isEmpty)
              _NoteLine(
                icon: Icons.check_circle_outline,
                text: l.evNoChanges,
                color: scheme.onSurfaceVariant,
              )
            else
              for (final n in evidence.changes)
                _NoteLine(
                  icon: _noteIcon(n),
                  text: fmt.note(n),
                  // 저장한 것이 하나면 대상은 분명하다 — 여럿이거나 지운 것만 밝힌다.
                  subject: evidence.rows.length == 1 && n.call != null
                      ? null
                      : n.subject,
                  color: scheme.onSurface,
                  accent: scheme.tertiary,
                ),
            const SizedBox(height: 20),
            _TeachBox(sentence: evidence.text, onTeach: onTeach),
          ],
        ),
      ),
    );
  }

  static IconData _noteIcon(VerificationNote n) => switch (n.kind) {
    NoteKind.inventedTimeRemoved ||
    NoteKind.amountlessDropped ||
    NoteKind.ghostAmountDropped ||
    NoteKind.calendarDropped ||
    NoteKind.zeroAmountSkipped => Icons.remove_circle_outline,
    NoteKind.amountlessToCalendar ||
    NoteKind.alarmToCalendar ||
    NoteKind.expenseToIncome => Icons.swap_horiz_rounded,
    _ => Icons.published_with_changes_rounded,
  };
}

/// 밑줄의 색과 모양 — 색을 못 가려도 모양(실선·이중선·파선·점선·물결)으로 구분된다.
({Color color, TextDecorationStyle style}) spanLook(
  ColorScheme scheme,
  EvidenceSpanKind kind,
) => switch (kind) {
  EvidenceSpanKind.date => (
    color: scheme.primary,
    style: TextDecorationStyle.solid,
  ),
  EvidenceSpanKind.time => (
    color: scheme.tertiary,
    style: TextDecorationStyle.double,
  ),
  EvidenceSpanKind.amount => (
    color: scheme.secondary,
    style: TextDecorationStyle.dashed,
  ),
  EvidenceSpanKind.what => (
    color: scheme.onSurfaceVariant,
    style: TextDecorationStyle.dotted,
  ),
  EvidenceSpanKind.repeat => (
    color: scheme.primary,
    style: TextDecorationStyle.wavy,
  ),
  EvidenceSpanKind.cue => (
    color: scheme.outline,
    style: TextDecorationStyle.wavy,
  ),
};

TextStyle _spanStyle(ColorScheme scheme, EvidenceSpanKind kind) {
  final look = spanLook(scheme, kind);
  return TextStyle(
    backgroundColor: look.color.withValues(alpha: 0.14),
    decoration: TextDecoration.underline,
    decorationColor: look.color,
    decorationStyle: look.style,
    decorationThickness: 2,
    fontWeight: FontWeight.w600,
  );
}

String _kindLabel(AppLocalizations l, EvidenceSpanKind k) => switch (k) {
  EvidenceSpanKind.date => l.evSpanDate,
  EvidenceSpanKind.time => l.evSpanTime,
  EvidenceSpanKind.amount => l.evSpanAmount,
  EvidenceSpanKind.what => l.evSpanWhat,
  EvidenceSpanKind.repeat => l.evSpanRepeat,
  EvidenceSpanKind.cue => l.evSpanCue,
};

class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// 원문 — 값을 만든 말에 밑줄.
class _SentenceCard extends StatelessWidget {
  const _SentenceCard({required this.evidence, required this.scrollable});

  final InputEvidence evidence;

  /// 사진 글자는 길 수 있다 — 높이를 묶고 안에서 민다.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.titleMedium;
    final t = evidence.text;
    final children = <InlineSpan>[];
    var at = 0;
    for (final s in evidence.spans) {
      if (s.start < at || s.end > t.length) continue;
      if (s.start > at) children.add(TextSpan(text: t.substring(at, s.start)));
      children.add(
        TextSpan(
          text: t.substring(s.start, s.end),
          style: _spanStyle(scheme, s.kind),
        ),
      );
      at = s.end;
    }
    if (at < t.length) children.add(TextSpan(text: t.substring(at)));
    Widget body = Text.rich(
      TextSpan(style: style, children: children),
      key: const ValueKey('evidence-sentence'),
    );
    if (scrollable) {
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: SingleChildScrollView(child: body),
      );
    }
    final typed = evidence.typed;
    if (typed != null) {
      // 입력 정규화가 문장을 폈다 — 친 문장을 먼저 밝히고, 밑줄은 편 문장에 긋는다.
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.evTypedAs(typed),
            key: const ValueKey('evidence-typed'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          body,
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: body,
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.kind});

  final EvidenceSpanKind kind;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final label = _kindLabel(l, kind);
    // 견본 글자에 원문과 같은 밑줄을 긋는다 — 모양만으로도 짝이 맞는다.
    return Text.rich(
      TextSpan(
        style: Theme.of(context).textTheme.labelMedium,
        children: [TextSpan(text: label, style: _spanStyle(scheme, kind))],
      ),
    );
  }
}

/// 저장한 것 한 건 — 칸마다 값과 출처.
class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.row, required this.fmt});

  final EvidenceRow row;
  final _Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = row.record;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_kindIcon(r.kind), size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  fmt.kind(r.kind),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in row.items) _ItemLine(item: item, fmt: fmt),
        ],
      ),
    );
  }

  static IconData _kindIcon(String kind) => switch (kind) {
    'calendar' => Icons.event,
    'expense' => Icons.payments_outlined,
    'income' => Icons.savings_outlined,
    'alarm' => Icons.alarm,
    'mood' => Icons.mood,
    'task' => Icons.task_alt,
    'goal' => Icons.flag_outlined,
    _ => Icons.check,
  };
}

class _ItemLine extends StatelessWidget {
  const _ItemLine({required this.item, required this.fmt});

  final EvidenceItem item;
  final _Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final source = fmt.source(item, scheme, text.bodySmall);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                fmt.field(item.field),
                style: text.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                fmt.value(item),
                style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 2),
          for (final (i, line) in source.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      i == 0
                          ? _sourceIcon(item.source)
                          : Icons.subdirectory_arrow_right,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text.rich(
                      line,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static IconData _sourceIcon(EvidenceSource s) => switch (s) {
    EvidenceSource.sentence => Icons.format_quote_rounded,
    EvidenceSource.clock => Icons.schedule_rounded,
    EvidenceSource.ampmGuess ||
    EvidenceSource.ampmCue ||
    EvidenceSource.partOfDay ||
    EvidenceSource.ruleFilled => Icons.rule_rounded,
    EvidenceSource.learned => Icons.school_outlined,
    EvidenceSource.userNote => Icons.lightbulb_outline,
    EvidenceSource.categoryCue => Icons.sell_outlined,
    EvidenceSource.usualLength => Icons.timelapse_rounded,
    EvidenceSource.inherited => Icons.subdirectory_arrow_right,
    EvidenceSource.pastSpend ||
    EvidenceSource.today ||
    EvidenceSource.receiptToday => Icons.today_outlined,
    EvidenceSource.allDay => Icons.wb_sunny_outlined,
    EvidenceSource.removed => Icons.remove_circle_outline,
    EvidenceSource.defaultName => Icons.label_outline,
    EvidenceSource.model => Icons.auto_awesome_outlined,
  };
}

class _NoteLine extends StatelessWidget {
  const _NoteLine({
    required this.icon,
    required this.text,
    required this.color,
    this.subject,
    this.accent,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color? accent;
  final String? subject;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: accent ?? color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  keepAll(text),
                  style: t.bodyMedium?.copyWith(color: color),
                ),
                if (subject != null)
                  Text(
                    subject!,
                    style: t.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 값·출처·기록을 문구로.
class _Fmt {
  _Fmt(this.l, {required this.korean, required this.now});

  final AppLocalizations l;
  final bool korean;
  final DateTime now;

  String kind(String k) => switch (k) {
    'calendar' => l.evKindCalendar,
    'expense' => l.evKindExpense,
    'income' => l.evKindIncome,
    'alarm' => l.evKindAlarm,
    'mood' => l.evKindMood,
    'task' => l.evKindTask,
    'goal' => l.evKindGoal,
    _ => k,
  };

  String field(EvidenceField f) => switch (f) {
    EvidenceField.title => l.evFieldTitle,
    EvidenceField.date => l.evFieldDate,
    EvidenceField.time => l.evFieldTime,
    EvidenceField.endTime => l.evFieldEnd,
    EvidenceField.amount => l.evFieldAmount,
    EvidenceField.category => l.evFieldCategory,
    EvidenceField.repeat => l.evFieldRepeat,
    EvidenceField.recurDay => l.evFieldRecurDay,
  };

  String day(String? ymdValue) =>
      formatResultDay(ymdValue, l, korean: korean, now: now, absolute: true);

  String time(String? hhmm) => formatResultTime(hhmm, l, korean: korean);

  String won(String? n) {
    final v = num.tryParse(n ?? '');
    return v == null ? (n ?? '') : l.amountWon(v.round());
  }

  String value(EvidenceItem i) {
    final v = i.value;
    switch (i.field) {
      case EvidenceField.title:
        return v ?? l.evDefaultName;
      case EvidenceField.date:
        return day(v);
      case EvidenceField.time:
      case EvidenceField.endTime:
        return v == null ? l.evAllDay : time(v);
      case EvidenceField.amount:
        return won(v);
      case EvidenceField.category:
        return v ?? l.evNoValue;
      case EvidenceField.repeat:
        return switch (v) {
          'daily' => l.evRepeatDaily,
          'weekly' => l.evRepeatWeekly,
          'monthly' => l.evRepeatMonthly,
          _ => v ?? l.evNoValue,
        };
      case EvidenceField.recurDay:
        return l.evDayOfMonth(v ?? '');
    }
  }

  /// 화살표 오른쪽 값 — 계산 결과를 그대로(시각은 24시간 표기, 날짜는 달력 날짜).
  String _arrowValue(EvidenceItem i) => switch (i.field) {
    EvidenceField.time || EvidenceField.endTime => i.value ?? '',
    _ => value(i),
  };

  /// 출처 문구(줄마다 하나). 문장의 말은 원문과 같은 밑줄로 긋는다.
  List<TextSpan> source(EvidenceItem i, ColorScheme scheme, TextStyle? base) {
    TextSpan quoted(String template, EvidenceSpan s) {
      // 문구의 자리표시(\u0001)에 밑줄 친 원문 조각을 끼운다 — 말의 순서는 번역문 그대로.
      final parts = template.split('\u0001');
      return TextSpan(
        children: [
          TextSpan(text: keepAll(parts.first)),
          TextSpan(text: keepAll(s.text), style: _spanStyle(scheme, s.kind)),
          if (parts.length > 1)
            TextSpan(text: keepAll(parts.sublist(1).join())),
        ],
      );
    }

    TextSpan plain(String s) => TextSpan(text: keepAll(s));
    TextSpan computed(String how) {
      final s = i.span!;
      final line = quoted(l.evSrcComputed('\u0001', _arrowValue(i)), s);
      return how.isEmpty
          ? line
          : TextSpan(
              children: [
                line,
                TextSpan(text: keepAll(' · $how')),
              ],
            );
    }

    final span = i.span;
    final quantity =
        i.field == EvidenceField.date ||
        i.field == EvidenceField.time ||
        i.field == EvidenceField.endTime ||
        i.field == EvidenceField.amount;
    switch (i.source) {
      case EvidenceSource.sentence:
        if (span == null) return [plain(l.evSrcModel)];
        if (!quantity) return [quoted(l.evSrcSentence('\u0001'), span)];
        return [computed(i.field == EvidenceField.date ? l.evHowMatches : '')];
      case EvidenceSource.clock:
        if (span == null) return [plain(l.evHowClock)];
        return [computed(l.evHowClock)];
      case EvidenceSource.ampmGuess:
        return [if (span != null) computed(''), plain(l.evSrcAmpmGuess)];
      case EvidenceSource.ampmCue:
        return [
          if (span != null) computed(''),
          if (i.cue != null) quoted(l.evSrcAmpmCue('\u0001'), i.cue!),
        ];
      case EvidenceSource.learned:
        return [if (span != null) computed(''), plain(l.evSrcLearned)];
      case EvidenceSource.userNote:
        return [plain(l.evSrcUserNote(i.note ?? ''))];
      case EvidenceSource.partOfDay:
        if (span == null) return [plain(l.evSrcPartOfDay(''))];
        return [quoted(l.evSrcPartOfDay('\u0001'), span)];
      case EvidenceSource.categoryCue:
        return [quoted(l.evSrcCategoryCue('\u0001'), i.cue!)];
      case EvidenceSource.usualLength:
        return [
          plain(l.evSrcUsualLength(formatEventLength(l, i.minutes ?? 0))),
        ];
      case EvidenceSource.inherited:
        return [plain(l.evSrcInherited)];
      case EvidenceSource.pastSpend:
        return [plain(l.evSrcPastSpend)];
      case EvidenceSource.today:
        return [plain(l.evSrcToday)];
      case EvidenceSource.receiptToday:
        return [plain(l.evSrcReceiptToday)];
      case EvidenceSource.allDay:
        return [plain(l.evSrcAllDay)];
      case EvidenceSource.removed:
        return [plain(l.evSrcRemoved)];
      case EvidenceSource.defaultName:
        return [plain(l.evSrcDefaultName)];
      case EvidenceSource.ruleFilled:
        return [
          if (span != null) quoted(l.evSrcSentence('\u0001'), span),
          plain(l.evSrcRuleFilled),
        ];
      case EvidenceSource.model:
        return [plain(l.evSrcModel)];
    }
  }

  String _change(String? before, String? after) =>
      before == null ? (after ?? '') : '$before → ${after ?? ''}';

  /// 검증 기록 한 건의 문장.
  String note(VerificationNote n) {
    switch (n.kind) {
      case NoteKind.inventedTimeRemoved:
        return l.evNoteInventedTime(time(n.before));
      case NoteKind.amountlessToCalendar:
        return n.fn == 'add_income'
            ? l.evNoteAmountlessIncome
            : l.evNoteAmountlessExpense;
      case NoteKind.amountlessDropped:
        return l.evNoteAmountlessDropped;
      case NoteKind.dateComputed:
      case NoteKind.dateInherited:
        return l.evNoteDate(
          _change(
            n.before == null ? null : day(n.before),
            day(n.after ?? ymd(now)),
          ),
        );
      case NoteKind.yearFixed:
        return l.evNoteYear(_change(day(n.before), day(n.after)));
      case NoteKind.pastSpendClamped:
        return l.evNotePastSpend(_change(day(n.before), day(n.after)));
      case NoteKind.timeFromRule:
      case NoteKind.ampmInferred:
        return l.evNoteTime(
          _change(n.before == null ? null : time(n.before), time(n.after)),
        );
      case NoteKind.relativeTime:
        return l.evNoteRelative(
          _change(n.before == null ? null : time(n.before), time(n.after)),
        );
      case NoteKind.recurDayFilled:
        return l.evNoteRecurDay(n.after ?? '');
      case NoteKind.amountComputed:
        return l.evNoteAmount(_change(won(n.before), won(n.after)));
      case NoteKind.ghostAmountDropped:
        return l.evNoteGhostAmount(won(n.before));
      case NoteKind.alarmToCalendar:
        return l.evNoteAlarmToCalendar;
      case NoteKind.expenseToIncome:
        return l.evNoteExpenseToIncome;
      case NoteKind.calendarDropped:
        return l.evNoteCalendarDropped;
      case NoteKind.titleFixed:
        return l.evNoteTitle(_change(n.before, n.after));
      case NoteKind.zeroAmountSkipped:
        return l.evNoteZeroAmount;
      case NoteKind.timeFromNote:
        return l.evNoteFromUser(n.before ?? '', time(n.after));
      case NoteKind.partOfDayTime:
        return l.evNotePartOfDay(n.before ?? '', time(n.after));
    }
  }
}

/// '다르게 이해했다면 알려 주세요' — 말로 알려 주면 기억해 두고(다음 입력부터 반영) 방금
/// 기록도 바로잡는다. 아래에 지금 기억하고 있는 것을 펼쳐 보고 잊게 할 수 있다.
class _TeachBox extends StatefulWidget {
  const _TeachBox({required this.sentence, this.onTeach});

  final String sentence;
  final Future<void> Function(String note)? onTeach;

  @override
  State<_TeachBox> createState() => _TeachBoxState();
}

class _TeachBoxState extends State<_TeachBox> {
  final _field = TextEditingController();
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    UserNotes.load();
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final note = _field.text.trim();
    if (note.isEmpty) return;
    final teach = widget.onTeach;
    if (teach != null) {
      // 입력바가 기억하고 바로잡은 뒤 결과를 알림으로 알린다 — 시트는 닫아 그 알림이 보이게.
      Navigator.of(context).pop();
      await teach(note);
      return;
    }
    await UserNotes.add(note, sentence: widget.sentence);
    if (!mounted) return;
    _field.clear();
    setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Section(l.evTeachTitle),
        Text(
          keepAll(l.evTeachBody),
          style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('evidence-teach'),
          controller: _field,
          minLines: 1,
          maxLines: 3,
          maxLength: UserNotes.maxChars,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _send(),
          onChanged: (_) => setState(() => _saved = false),
          decoration: InputDecoration(
            hintText: l.evTeachHint,
            border: const OutlineInputBorder(),
            isDense: true,
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _saved
                  ? Text(
                      keepAll(l.evTeachSaved),
                      style: tt.bodySmall?.copyWith(color: scheme.primary),
                    )
                  : const SizedBox.shrink(),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _field,
              builder: (context, v, _) => FilledButton(
                onPressed: v.text.trim().isEmpty ? null : _send,
                child: Text(l.evTeachSend),
              ),
            ),
          ],
        ),
        ValueListenableBuilder<List<UserNote>>(
          valueListenable: UserNotes.notes,
          builder: (context, notes, _) => notes.isEmpty
              ? const SizedBox.shrink()
              : Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: const Key('evidence-memory'),
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    title: Text(
                      l.evTeachMemory(notes.length),
                      style: tt.labelLarge,
                    ),
                    children: [
                      for (final n in notes)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.lightbulb_outline,
                            size: 20,
                          ),
                          title: Text(keepAll(n.text)),
                          trailing: TextButton(
                            onPressed: () => UserNotes.remove(n),
                            child: Text(l.evTeachForget),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

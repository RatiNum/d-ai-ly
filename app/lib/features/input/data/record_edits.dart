import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/record_edit_rules.dart';
import '../../../core/utils/category.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/alarm_provider.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/mood_provider.dart';
import '../../calendar/data/calendar_views.dart' show hhmmMinutes, minutesHhmm;
import 'applied_record.dart';
import 'record_change.dart';
import 'record_targets.dart';

/// 대상이 여럿일 때 사용자에게 고르게 한다. 고른 후보의 순번, 고르지 않으면 null.
typedef TargetChooser = Future<int?> Function(TargetQuestion question);

/// 어느 기록인지 묻는 내용 — [choices] 는 후보를 결과 줄과 같은 꼴로 보여 줄 재료다.
@immutable
class TargetQuestion {
  const TargetQuestion({
    required this.kind,
    required this.delete,
    required this.choices,
  });

  /// 'calendar' | 'expense' | 'income' | 'alarm'
  final String kind;
  final bool delete;
  final List<AppliedRecord> choices;
}

/// 고치기·지우기가 아무것도 바꾸지 않은 까닭 — 결과 줄이 알린다.
enum EditNoticeKind {
  /// 단서에 맞는 기록이 없다.
  notFound,

  /// 후보가 여럿인데 고르지 않았다(시트를 닫았거나 물을 화면이 없다).
  notChosen,

  /// 바꿀 값을 읽지 못했다('회의 좀 바꿔줘').
  noChange,

  /// '방금 거 취소'인데 되돌릴 바로 앞 입력이 없다.
  nothingToUndo,
}

@immutable
class EditNotice {
  const EditNotice(this.kind, {this.recordKind, this.hint});

  final EditNoticeKind kind;
  final String? recordKind;
  final String? hint;
}

/// 결과 줄에 쓸 알림 문장(여럿이면 첫 것). 알림이 없으면 null.
String? editNoticeText(AppLocalizations l, List<EditNotice> notices) {
  if (notices.isEmpty) return null;
  final n = notices.first;
  final what = switch (n.recordKind) {
    'expense' => l.editKindExpense,
    'income' => l.editKindIncome,
    'alarm' => l.editKindAlarm,
    _ => l.editKindEvent,
  };
  final hint = n.hint?.trim() ?? '';
  return switch (n.kind) {
    EditNoticeKind.notFound =>
      hint.isEmpty ? l.editNotFoundNoHint(what) : l.editNotFound(hint, what),
    EditNoticeKind.notChosen => l.editNotChosen,
    EditNoticeKind.noChange => l.editNoChange,
    EditNoticeKind.nothingToUndo => l.editNothingToUndo,
  };
}

/// edit_record·delete_record 를 실행한다 — 디스패처가 넘긴다.
///
/// LLM 은 함수와 단서만 골랐다. 여기서 실제 기록을 찾고([pickTargets]), 새 날짜·시각을
/// 코드로 계산하고(record_edit_rules), 하나면 바꾸고, 없으면 아무것도 쓰지 않고 알리고,
/// 여럿이면 사용자에게 고르게 한다. 바꾼 것은 [applied] 에 앞뒤와 함께 남겨 결과 줄의
/// '되돌리기'가 원래대로 되살린다.
class RecordEdits {
  RecordEdits(
    this._ref, {
    required this.applied,
    required this.notices,
    required this.alarmDefaultLabel,
    required this.onAlarmFailed,
    this.chooseTarget,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final WidgetRef _ref;
  final List<AppliedRecord> applied;
  final List<EditNotice> notices;
  final String alarmDefaultLabel;
  final void Function() onAlarmFailed;
  final TargetChooser? chooseTarget;
  final DateTime Function() _clock;

  RecordEditor get _editor => RecordEditor(EditorDeps.ofRef(_ref));

  static String? _kindOf(Object? k) => switch (k) {
    'event' || 'calendar' || 'schedule' => 'calendar',
    'expense' => 'expense',
    'income' => 'income',
    'alarm' => 'alarm',
    'last' => 'last',
    _ => null,
  };

  Future<void> apply(String name, Map<String, dynamic> args) async {
    final delete = name == 'delete_record';
    final kind = _kindOf(args['kind']);
    if (kind == null) {
      notices.add(const EditNotice(EditNoticeKind.noChange));
      return;
    }
    if (kind == 'last') {
      if (!delete) {
        notices.add(const EditNotice(EditNoticeKind.noChange));
        return;
      }
      await _undoLast();
      return;
    }
    final now = _clock();
    final hintText = (args['target_hint'] as String?)?.trim() ?? '';
    final hint = EditHint.parse(
      hintText,
      targetDate: args['target_date'],
      now: now,
    );
    final rows = await _candidates(kind, hint, now);
    final picked = pickTargets(
      hint,
      [for (final r in rows.values) _candidate(kind, r)],
      kind: kind,
      today: ymd(now),
    );
    if (picked.isEmpty) {
      notices.add(
        EditNotice(EditNoticeKind.notFound, recordKind: kind, hint: hintText),
      );
      return;
    }
    var target = picked.first;
    if (picked.length > 1) {
      final shown = picked.take(6).toList();
      final chosen = await chooseTarget?.call(
        TargetQuestion(
          kind: kind,
          delete: delete,
          choices: [
            for (final c in shown) _record(kind, rows[c.id]!, 'choice'),
          ],
        ),
      );
      if (chosen == null || chosen < 0 || chosen >= shown.length) {
        notices.add(EditNotice(EditNoticeKind.notChosen, recordKind: kind));
        return;
      }
      target = shown[chosen];
    }
    final before = rows[target.id]!;
    final after = delete ? null : _edited(kind, before, args, now);
    if (!delete && (after == null || _same(before, after))) {
      notices.add(EditNotice(EditNoticeKind.noChange, recordKind: kind));
      return;
    }
    try {
      final done = await _editor.apply(
        RecordChange(kind: kind, id: target.id, before: before, after: after),
      );
      applied.add(
        _record(
          kind,
          done.after ?? before,
          delete ? 'delete' : 'edit',
          change: done,
        ),
      );
    } on AlarmRescheduleFailed {
      onAlarmFailed();
    }
  }

  // ── 후보 ─────────────────────────────────────────────────────────────────

  /// 종류별 후보 행(id → 행). '방금 넣은 …'이면 바로 앞 입력의 그 종류 기록만.
  Future<Map<int, Map<String, Object?>>> _candidates(
    String kind,
    EditHint hint,
    DateTime now,
  ) async {
    final today = DateTime(now.year, now.month, now.day);
    final out = <int, Map<String, Object?>>{};
    switch (kind) {
      case 'calendar':
        // 반복 일정의 틀(회차를 펼치는 행)은 고치지 않는다 — 한 행을 바꾸면 회차 전체가 바뀐다.
        final from = ymd(today.subtract(const Duration(days: 30)));
        final to = ymd(today.add(const Duration(days: 180)));
        for (final e
            in await _ref.read(calendarRepositoryProvider).getAllEvents()) {
          final repeat = e['repeat'] as String?;
          if (repeat != null && repeat != 'none') continue;
          final date = e['date'] as String? ?? '';
          if (hint.date == null &&
              (date.compareTo(from) < 0 || date.compareTo(to) > 0)) {
            continue;
          }
          out[e['id'] as int] = Map<String, Object?>.from(e);
        }
      case 'expense':
      case 'income':
        final repo = _ref.read(expensesRepositoryProvider);
        final months = hint.date != null
            ? {hint.date!.substring(0, 7)}
            : {ym(today), ym(DateTime(today.year, today.month - 1, 1))};
        final from = ymd(today.subtract(const Duration(days: 31)));
        for (final m in months) {
          final rows = kind == 'expense'
              ? await repo.getExpensesByMonth(m)
              : await repo.getIncomesByMonth(m);
          for (final r in rows) {
            final date = r['date'] as String? ?? '';
            if (hint.date == null &&
                (date.compareTo(from) < 0 || date.compareTo(ymd(today)) > 0)) {
              continue;
            }
            out[r['id'] as int] = Map<String, Object?>.from(r);
          }
        }
      case 'alarm':
        final alarms = await _ref.read(alarmStoreProvider).all(now: now);
        for (final a in alarms) {
          out[a.id] = a.toJson();
        }
    }
    if (hint.recent) {
      final ids = _lastIds(kind);
      if (ids.isNotEmpty) out.removeWhere((id, _) => !ids.contains(id));
    }
    return out;
  }

  Set<int> _lastIds(String kind) {
    final last = _ref.read(lastInputProvider);
    if (last == null || last.expiredAt(_clock())) return const {};
    return {
      for (final r in last.records)
        if (r.id != null && (r.kind == kind || r.change?.kind == kind)) r.id!,
    };
  }

  EditCandidate _candidate(String kind, Map<String, Object?> r) {
    final id = r['id'] as int;
    switch (kind) {
      case 'calendar':
        return EditCandidate(
          id: id,
          texts: [r['title'] as String? ?? ''],
          date: r['date'] as String?,
          time: r['time'] as String?,
        );
      case 'alarm':
        return EditCandidate(
          id: id,
          texts: [r['label'] as String? ?? ''],
          date: r['date'] as String?,
          time: r['time'] as String?,
        );
      default:
        return EditCandidate(
          id: id,
          texts: [
            for (final k in ['merchant', 'category', 'memo'])
              if (r[k] is String) r[k] as String,
          ],
          date: r['date'] as String?,
          amount: (r['amount'] as num?)?.round(),
          category: r['category'] as String?,
        );
    }
  }

  // ── 새 값 ────────────────────────────────────────────────────────────────

  /// 고친 뒤의 행. 바꿀 값을 하나도 읽지 못했으면 null.
  ///
  /// 사용자가 말한 값(금액·'오후 4시')은 그대로 쓰고, 말로 준 날짜·시각은 코드가 계산한다.
  /// 시각이 있는 일정을 옮기면 길이를 지켜 끝 시각도 옮긴다.
  Map<String, Object?>? _edited(
    String kind,
    Map<String, Object?> before,
    Map<String, dynamic> args,
    DateTime now,
  ) {
    final after = Map<String, Object?>.from(before);
    final newDate = resolveEditDate(args['new_date'], now: now);
    final shift = parseEditShift(args['shift']);
    final title = _text(args['new_title']);
    final amount = _amount(args['new_amount']);
    final category = _text(args['new_category']);
    var changed = false;

    String? shiftDay(String? date, int days) {
      final d = DateTime.tryParse(date ?? '');
      return d == null ? null : ymd(DateTime(d.year, d.month, d.day + days));
    }

    switch (kind) {
      case 'calendar':
        final oldTime = before['time'] as String?;
        final newTime = resolveEditTime(args['new_time'], original: oldTime);
        if (newDate != null) {
          after['date'] = newDate;
          changed = true;
        } else if (shift != null && shift.days != 0) {
          after['date'] = shiftDay(before['date'] as String?, shift.days);
          changed = after['date'] != null;
        }
        String? start = newTime;
        if (start == null && shift != null && shift.minutes != 0) {
          final s = hhmmMinutes(oldTime);
          if (s != null) {
            // 자정을 넘기면 날짜도 넘긴다.
            final total = s + shift.minutes;
            final days = (total / (24 * 60)).floor();
            start = minutesHhmm(total - days * 24 * 60);
            if (days != 0) {
              after['date'] = shiftDay(after['date'] as String?, days);
            }
          }
        }
        if (start != null) {
          after['time'] = start;
          after['end_time'] = _keptEnd(oldTime, before['end_time'], start);
          changed = true;
        }
        if (title != null) {
          after['title'] = title;
          changed = true;
        }
      case 'expense':
      case 'income':
        if (amount != null) {
          after['amount'] = amount.toDouble();
          changed = true;
        }
        if (category != null) {
          after['category'] = kind == 'income'
              ? normalizeIncomeCategory(category)
              : normalizeCategory(category);
          changed = true;
        }
        if (kind == 'expense' && title != null) {
          after['merchant'] = title;
          changed = true;
        }
        if (newDate != null) {
          after['date'] = newDate;
          changed = true;
        } else if (shift != null && shift.days != 0) {
          after['date'] = shiftDay(before['date'] as String?, shift.days);
          changed = after['date'] != null;
        }
      case 'alarm':
        final oldTime = before['time'] as String?;
        var time = resolveEditTime(
          args['new_time'],
          original: oldTime,
          alarm: true,
        );
        if (time == null && shift != null && shift.minutes != 0) {
          final s = hhmmMinutes(oldTime);
          if (s != null) {
            time = minutesHhmm(
              ((s + shift.minutes) % (24 * 60) + 24 * 60) % (24 * 60),
            );
          }
        }
        if (time != null) {
          after['time'] = time;
          changed = true;
        }
        // 날짜는 한 번 울리는 알람에만 있다(반복 알람의 날짜는 무시한다).
        if (newDate != null && (before['repeat'] as String?) == null) {
          after['date'] = newDate;
          changed = true;
        }
        if (title != null) {
          after['label'] = title;
          changed = true;
        }
    }
    return changed ? after : null;
  }

  /// 시작이 [to] 로 옮겨 갈 때 길이를 지킨 끝. 끝이 없으면 null(종일·끝 없는 일정).
  static String? _keptEnd(String? start, Object? end, String to) {
    final s = hhmmMinutes(start), e = hhmmMinutes(end), t = hhmmMinutes(to);
    if (e == null) return null;
    if (s == null || t == null) return end as String?;
    // 끝이 시작보다 앞인 잘못된 행은 1시간으로 본다(캘린더 격자와 같은 규칙).
    return minutesHhmm(t + (e > s ? e - s : 60));
  }

  static bool _same(Map<String, Object?> a, Map<String, Object?> b) =>
      a.length == b.length && a.keys.every((k) => a[k] == b[k]);

  static String? _text(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static int? _amount(Object? v) {
    final n = v is num
        ? v
        : (v is String ? num.tryParse(v.replaceAll(',', '')) : null);
    return n == null || n <= 0 ? null : n.round();
  }

  // ── 결과 레코드 ──────────────────────────────────────────────────────────

  /// 결과 줄·후보 줄에 쓸 기록. [as] 는 'edit'·'delete'·'undo'·'choice'(후보는 원래 종류로).
  AppliedRecord _record(
    String kind,
    Map<String, Object?> row,
    String as, {
    RecordChange? change,
    bool undoable = true,
  }) {
    final id = change?.id ?? row['id'] as int?;
    final shownKind = as == 'choice' ? kind : as;
    switch (kind) {
      case 'calendar':
        return AppliedRecord(
          kind: shownKind,
          id: id,
          title: row['title'] as String?,
          date: row['date'] as String?,
          time: row['time'] as String?,
          endTime: row['end_time'] as String?,
          change: change,
          undoable: undoable,
        );
      case 'alarm':
        final label = row['label'] as String?;
        final t = label?.replaceFirst(RegExp(r'\s*(알람|알림)$'), '').trim();
        return AppliedRecord(
          kind: shownKind,
          id: id,
          title: (t == null || t.isEmpty || t == alarmDefaultLabel) ? null : t,
          date: row['date'] as String?,
          time: row['time'] as String?,
          repeat: row['repeat'] as String?,
          change: change,
          undoable: undoable,
        );
      case 'task':
        return AppliedRecord(
          kind: shownKind,
          id: id,
          title: row['title'] as String?,
          change: change,
          undoable: undoable,
        );
      default:
        final date = row['date'] as String?;
        return AppliedRecord(
          kind: shownKind,
          id: id,
          title: kind == 'expense'
              ? (_text(row['merchant']) ?? _text(row['category']))
              : _text(row['category']),
          date: date,
          amount: (row['amount'] as num?)?.round(),
          month: date != null && date.length >= 7 ? date.substring(0, 7) : null,
          category: row['category'] as String?,
          change: change,
          undoable: undoable,
        );
    }
  }

  // ── 방금 거 취소 ─────────────────────────────────────────────────────────

  /// 바로 앞 입력에서 저장한 것을 되돌린다. 일정·지출·수입·알람·완료한 할 일과 문장으로
  /// 고친 것은 결과 줄의 '되돌리기'로 다시 살릴 수 있다. 기분·목표는 지우기만 한다(되살릴
  /// 길이 없어 그 결과 줄에는 '되돌리기'를 달지 않는다).
  Future<void> _undoLast() async {
    final last = _ref.read(lastInputProvider);
    if (last == null || last.expiredAt(_clock()) || last.records.isEmpty) {
      notices.add(const EditNotice(EditNoticeKind.nothingToUndo));
      return;
    }
    _ref.read(lastInputProvider.notifier).forget();
    final editor = _editor;
    for (final r in last.records.reversed) {
      final id = r.id;
      if (id == null || !r.undoable) continue;
      final change = r.change;
      try {
        if (change != null) {
          // 문장으로 고치거나 지운 것 — 앞뒤를 바꿔 적용하면 원래대로다.
          final done = await editor.revert(change);
          applied.add(
            _record(
              change.kind,
              done.after ?? done.before ?? const {},
              'undo',
              change: done,
            ),
          );
          continue;
        }
        switch (r.kind) {
          case 'calendar' || 'expense' || 'income' || 'alarm':
            final row = await _rowOf(r);
            if (row == null) continue;
            final done = await editor.apply(
              RecordChange(kind: r.kind, id: id, before: row),
            );
            applied.add(_record(r.kind, row, 'undo', change: done));
          case 'task':
            final row = {'id': id, 'title': r.title, 'goal_id': r.goalId};
            final done = await editor.apply(
              RecordChange(
                kind: 'task',
                id: id,
                before: {...row, 'is_done': 1},
                after: {...row, 'is_done': 0},
              ),
            );
            applied.add(_record('task', row, 'undo', change: done));
          case 'mood':
            await _ref.read(moodRepositoryProvider).deleteMood(id);
            EditorDeps.ofRef(_ref).moodChanged();
            applied.add(AppliedRecord(kind: 'undo', id: id, undoable: false));
          case 'goal':
            await _ref.read(goalsRepositoryProvider).deleteGoal(id);
            EditorDeps.ofRef(_ref).goalDeleted(id);
            applied.add(
              AppliedRecord(
                kind: 'undo',
                id: id,
                title: r.title,
                undoable: false,
              ),
            );
        }
      } on AlarmRescheduleFailed {
        onAlarmFailed();
      }
    }
    if (applied.isEmpty) {
      notices.add(const EditNotice(EditNoticeKind.nothingToUndo));
    }
  }

  /// 방금 저장한 기록의 지금 행(지웠으면 null).
  Future<Map<String, Object?>?> _rowOf(AppliedRecord r) async {
    final id = r.id!;
    switch (r.kind) {
      case 'calendar':
        final all = await _ref.read(calendarRepositoryProvider).getAllEvents();
        return _find(all, id);
      case 'expense':
      case 'income':
        final repo = _ref.read(expensesRepositoryProvider);
        final months = {r.month ?? ym(_clock()), ym(_clock())};
        for (final m in months) {
          final rows = r.kind == 'expense'
              ? await repo.getExpensesByMonth(m)
              : await repo.getIncomesByMonth(m);
          final row = _find(rows, id);
          if (row != null) return row;
        }
        return null;
      case 'alarm':
        final alarms = await _ref.read(alarmStoreProvider).all(now: _clock());
        return alarms.where((a) => a.id == id).firstOrNull?.toJson();
    }
    return null;
  }

  static Map<String, Object?>? _find(List<Map<String, dynamic>> rows, int id) {
    final row = rows.where((e) => e['id'] == id).firstOrNull;
    return row == null ? null : Map<String, Object?>.from(row);
  }
}

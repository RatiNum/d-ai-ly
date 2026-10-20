import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;

import '../../core/database/database_helper.dart';
import '../../core/learning/learning_source.dart';
import '../../core/utils/date_keys.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/clock_provider.dart';
import '../../providers/expenses_provider.dart';
import '../goals/data/saving_service.dart';
import 'recurrence_service.dart';
import 'recurring_detect.dart';

/// 정기 지출·수입 감지 — 매달 같은 돈이 비슷한 날에 나가면 반복으로 등록하자고 묻는다.
///
/// 꺼져 있으면 아무것도 찾지 않는다(카드가 뜨지 않는다). 초기화하면 그 시각 이후 기록만
/// 보고, '아니요'로 거절한 반복과 등록 기록(사실 목록)도 지운다. 등록한 반복 자체는
/// 정기 항목이라 그대로 둔다.
class RecurringDetectLearning extends LearningSource {
  const RecurringDetectLearning({this.clock});

  /// 지금 시각(테스트 주입용, 기본 [DateTime.now]).
  final DateTime Function()? clock;

  static const sourceId = 'recurring_detect';
  static const _dismissedKey = 'learning.$sourceId.dismissed';
  static const _registeredKey = 'learning.$sourceId.registered';

  /// 몇 달을 거슬러 볼까(이번 달 포함).
  static const _lookbackMonths = 13;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.recurringLearnTitle;

  @override
  String description(AppLocalizations l) => l.recurringLearnDesc;

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final out = <LearnedFact>[];
    final db = await DatabaseHelper.database;
    for (final e in await _entries(_registeredKey)) {
      // 지금도 반복인 것만(나중에 지웠거나 반복을 끈 것은 빼고).
      final alive = await db.query(
        e.income ? 'incomes' : 'expenses',
        columns: ['id'],
        where: 'id = ? AND is_recurring = 1',
        whereArgs: [e.latestId],
      );
      if (alive.isEmpty) continue;
      out.add(
        LearnedFact(
          l.recurringFactRegistered(e.day, e.name, l.amountWon(e.amount)),
          icon: Icons.event_repeat,
        ),
      );
    }
    for (final s in await detect()) {
      out.add(
        LearnedFact(
          l.recurringFactSuggested(s.day, s.name, l.amountWon(s.amount)),
          icon: Icons.event_repeat,
        ),
      );
    }
    return out;
  }

  @override
  Future<void> reset() async {
    await super.reset();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dismissedKey);
    await prefs.remove(_registeredKey);
  }

  /// 지금 물어볼 반복들(먼저 보일 것부터). 꺼져 있으면 빈 목록.
  Future<List<RecurringSeries>> detect({DateTime? now}) async {
    if (!await isEnabled()) return const [];
    final today = now ?? (clock ?? DateTime.now)();
    final since = await LearningPrefs.since(id);
    final dismissed = await _entries(_dismissedKey);
    final from = ymd(
      DateTime(today.year, today.month - _lookbackMonths + 1, 1),
    );
    final db = await DatabaseHelper.database;
    final out = <RecurringSeries>[];
    for (final income in const [false, true]) {
      final table = income ? 'incomes' : 'expenses';
      // 정기 템플릿이 펼친 지출 회차(source='recurring')는 사용자가 적은 기록이 아니다 —
      // 템플릿을 지운 뒤 남은 회차가 다시 반복으로 보이면 안 된다.
      final rows = await db.query(
        table,
        where:
            'IFNULL(is_recurring, 0) = 0 AND date >= ?'
            "${income ? '' : " AND IFNULL(source, '') != 'recurring'"}",
        whereArgs: [from],
      );
      final templates = await db.query(table, where: 'is_recurring = 1');
      out.addAll(
        detectRecurringSeries(
          rows: [
            for (final r in rows)
              if (_createdSince(r, since)) r,
          ],
          templates: templates,
          income: income,
          today: today,
          dismissed: dismissed,
        ),
      );
    }
    out.sort(compareRecurringSeries);
    return out;
  }

  /// '아니요' — 이 반복은 다시 묻지 않는다.
  Future<void> dismiss(RecurringSeries s) => _addEntry(_dismissedKey, s);

  /// '등록' — 가장 최근 회차를 매달 반복 템플릿으로 바꾼다(is_recurring=1, recur_day=가장
  /// 흔한 날). 새 행을 만들지 않는다: 템플릿 행이 곧 그 달의 항목이라(RecurrenceService)
  /// 이미 적어 둔 이번 달 몫이 두 번 잡히지 않는다. 최근 회차가 지난달이면 펼치기가
  /// 이번 달 회차를 만든다. 그사이 그 행이 지워졌거나 이미 반복이면 null.
  Future<RecurringRegistration?> register(
    RecurringSeries s, {
    Future<void> Function()? expand,
  }) async {
    final db = await DatabaseHelper.database;
    final table = s.income ? 'incomes' : 'expenses';
    final before = await db.query(
      table,
      columns: ['recur_day'],
      where: 'id = ? AND IFNULL(is_recurring, 0) = 0',
      whereArgs: [s.latestId],
    );
    if (before.isEmpty) return null;
    final maxId =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT MAX(id) FROM $table'),
        ) ??
        0;
    await db.update(
      table,
      {'is_recurring': 1, 'recur_day': s.day},
      where: 'id = ?',
      whereArgs: [s.latestId],
    );
    await _addEntry(_registeredKey, s);
    await (expand ?? () => RecurrenceService().run())();
    return RecurringRegistration(
      series: s,
      maxIdBefore: maxId,
      recurDayBefore: (before.first['recur_day'] as num?)?.toInt(),
    );
  }

  /// 등록 되돌리기 — 그 뒤에 펼쳐진 회차를 지우고(수입은 저축 배분도 빼고) 템플릿을 원래
  /// 행으로 돌린다. 등록 전부터 있던 행은 지우지 않는다(id 로 가른다). 저축 배분을 뺐으면 true.
  Future<bool> undo(RecurringRegistration r, {SavingService? saving}) async {
    final db = await DatabaseHelper.database;
    final s = r.series;
    final table = s.income ? 'incomes' : 'expenses';
    final kinds = s.income
        ? const ['income', RecurrenceService.allocPendingKind]
        : const ['expense'];
    final tpl = await db.query(table, where: 'id = ?', whereArgs: [s.latestId]);
    final category = tpl.isEmpty ? s.category : tpl.first['category'];
    final amount = tpl.isEmpty ? s.amount : tpl.first['amount'];
    final logged = await db.query(
      'recurrence_log',
      columns: ['occ_date'],
      where: 'kind = ? AND template_id = ?',
      whereArgs: [kinds.first, s.latestId],
    );
    var released = false;
    for (final row in logged) {
      final made = await db.query(
        table,
        columns: ['id'],
        where:
            "id > ? AND date = ? AND IFNULL(category, '') = IFNULL(?, '') "
            'AND amount = ? AND IFNULL(is_recurring, 0) = 0',
        whereArgs: [r.maxIdBefore, row['occ_date'], category, amount],
      );
      for (final m in made) {
        final id = m['id'] as int;
        if (s.income &&
            await (saving ?? SavingService()).releaseIncome(id) != null) {
          released = true;
        }
        await db.delete(table, where: 'id = ?', whereArgs: [id]);
      }
    }
    await db.delete(
      'recurrence_log',
      where:
          'kind IN (${List.filled(kinds.length, '?').join(', ')}) '
          'AND template_id = ?',
      whereArgs: [...kinds, s.latestId],
    );
    await db.update(
      table,
      {'is_recurring': 0, 'recur_day': r.recurDayBefore},
      where: 'id = ?',
      whereArgs: [s.latestId],
    );
    await _removeEntry(_registeredKey, s);
    return released;
  }

  static bool _createdSince(Map<String, dynamic> row, DateTime? since) {
    if (since == null) return true;
    final created = DateTime.tryParse(row['created_at'] as String? ?? '');
    return created != null && !created.isBefore(since);
  }

  static Future<List<RecurringSeries>> _entries(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final out = <RecurringSeries>[];
    for (final raw in prefs.getStringList(key) ?? const <String>[]) {
      try {
        out.add(_decode(jsonDecode(raw) as Map<String, dynamic>));
      } catch (e) {
        debugPrint('recurring entry skipped: $e');
      }
    }
    return out;
  }

  static Future<void> _addEntry(String key, RecurringSeries s) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(key) ?? const <String>[];
    await prefs.setStringList(key, [...list, jsonEncode(_encode(s))]);
  }

  static Future<void> _removeEntry(String key, RecurringSeries s) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(key) ?? const <String>[];
    final target = jsonEncode(_encode(s));
    await prefs.setStringList(key, [
      for (final e in list)
        if (e != target) e,
    ]);
  }

  static Map<String, Object?> _encode(RecurringSeries s) => {
    'i': s.income,
    'c': s.category,
    'l': s.label,
    'a': s.amount,
    'd': s.day,
    'id': s.latestId,
  };

  static RecurringSeries _decode(Map<String, dynamic> m) => RecurringSeries(
    income: m['i'] == true,
    category: m['c'] as String?,
    label: m['l'] as String?,
    amount: (m['a'] as num).toInt(),
    day: (m['d'] as num).toInt(),
    months: 0,
    latestId: (m['id'] as num).toInt(),
    latestDate: '',
  );
}

/// [RecurringDetectLearning.register] 한 번 — 되돌리기 재료.
@immutable
class RecurringRegistration {
  const RecurringRegistration({
    required this.series,
    required this.maxIdBefore,
    required this.recurDayBefore,
  });

  final RecurringSeries series;

  /// 등록 직전 그 표의 가장 큰 id — 이보다 큰 행만 등록이 만든 회차다.
  final int maxIdBefore;

  /// 템플릿으로 바꾸기 전의 recur_day(되돌릴 때 그대로 둔다).
  final int? recurDayBefore;
}

final recurringDetectLearningProvider = Provider<RecurringDetectLearning>(
  (_) => const RecurringDetectLearning(),
);

/// 가계부 맨 위 카드에 보일 반복 하나(없으면 null). 이번 달 가계부가 바뀌면 다시 찾는다.
final recurringSuggestionProvider =
    FutureProvider.autoDispose<RecurringSeries?>((ref) async {
      final today = ref.watch(currentDayProvider);
      ref.watch(expensesProvider(ym(today)));
      ref.watch(incomesProvider(ym(today)));
      final found = await ref
          .watch(recurringDetectLearningProvider)
          .detect(now: today);
      return found.isEmpty ? null : found.first;
    });

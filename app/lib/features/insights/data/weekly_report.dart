/// 주간 회고 리포트 — 저장·생성·기본 문장.
///
/// 집계는 기기(weekly_stats.dart), 문장만 서버(/insights/report, insights_report
/// 게이트). 서버를 못 쓰면(잠긴 플랜·오프라인·숫자 가드) 기기의 기본 문장으로
/// 같은 리포트를 보여 준다 — 리포트가 '없는' 주는 만들지 않는다.
library;

import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/network/dio_factory.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import 'weekly_stats.dart';

class WeeklyReport {
  const WeeklyReport({
    required this.stats,
    this.summary,
    this.suggestion,
    this.source = 'template',
    this.isFinal = true,
    required this.createdAt,
  });

  final WeeklyStats stats;

  /// 서버 문장(source == 'llm'). null 이면 화면이 [templateReport] 로 채운다.
  final String? summary;
  final String? suggestion;
  final String source;

  /// 주가 끝난 뒤 만든 리포트. false 면 진행 중인 주이거나 오프라인이라 다음
  /// 점검 때 다시 만든다.
  final bool isFinal;
  final DateTime createdAt;

  String get weekKey => ymd(stats.weekStart);

  Map<String, dynamic> toJson() => {
    'stats': stats.toJson(),
    'summary': summary,
    'suggestion': suggestion,
    'source': source,
    'final': isFinal,
    'created_at': createdAt.toIso8601String(),
  };

  factory WeeklyReport.fromJson(Map<String, dynamic> j) => WeeklyReport(
    stats: WeeklyStats.fromJson(Map<String, dynamic>.from(j['stats'] as Map)),
    summary: j['summary'] as String?,
    suggestion: j['suggestion'] as String?,
    source: (j['source'] as String?) ?? 'template',
    isFinal: j['final'] as bool? ?? true,
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}

/// 리포트 보관(최근 12주). 다시 만들 수 있는 파생 데이터라 DB 스키마를 늘리지 않고
/// 설정 저장소에 둔다.
class WeeklyReportStore {
  static const prefsKey = 'weekly_reports';
  static const _key = prefsKey;
  static const keep = 12;

  Future<List<WeeklyReport>> all() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return [];
      final list = [
        for (final j in jsonDecode(raw) as List)
          WeeklyReport.fromJson(Map<String, dynamic>.from(j as Map)),
      ]..sort((a, b) => b.weekKey.compareTo(a.weekKey));
      return list;
    } catch (e) {
      debugPrint('weekly reports unreadable: $e');
      return [];
    }
  }

  Future<WeeklyReport?> get(DateTime weekStart) async {
    final key = ymd(weekStart);
    for (final r in await all()) {
      if (r.weekKey == key) return r;
    }
    return null;
  }

  Future<void> save(WeeklyReport report) async {
    final list = (await all())
      ..removeWhere((r) => r.weekKey == report.weekKey)
      ..add(report)
      ..sort((a, b) => b.weekKey.compareTo(a.weekKey));
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode([for (final r in list.take(keep)) r.toJson()]),
    );
  }
}

/// 서버 문장 요청. 게이트 거부(402)·실패·가드는 null(기본 문장), 네트워크 단절은 throw.
class InsightsApiService {
  InsightsApiService([Dio? dio]) : _dio = dio ?? buildDio();

  final Dio _dio;

  Future<({String summary, String? suggestion})?> report(
    Map<String, dynamic> stats,
  ) async {
    try {
      final res = await _dio.post(ApiConstants.insightsReport, data: stats);
      final data = res.data as Map<String, dynamic>;
      final summary = data['summary'] as String?;
      if (data['success'] != true ||
          data['source'] != 'llm' ||
          summary == null) {
        // 기본 문장으로 넘어간 까닭을 남긴다 — 숫자 가드(guarded)인지 거부·오류인지
        // 리허설 로그로 가릴 수 있게(10-06 리허설 결함 5).
        debugPrint(
          'weekly report fallback: success=${data['success']} '
          'source=${data['source']} invented=${data['invented']} '
          'error=${data['error_code']}',
        );
        return null;
      }
      return (summary: summary, suggestion: data['suggestion'] as String?);
    } on DioException catch (e) {
      if (e.response != null) {
        debugPrint('weekly report fallback: HTTP ${e.response?.statusCode}');
        return null; // 서버가 답했다(게이트 거부 등)
      }
      debugPrint('weekly report offline: ${e.type}');
      rethrow;
    }
  }
}

/// 리포트를 만들 주. 일요일 저녁(18시~)이면 이번 주, 그 외에는 지난주.
DateTime dueWeekStart(DateTime now) {
  final monday = mondayOf(now);
  if (now.weekday == DateTime.sunday && now.hour >= 18) return monday;
  return monday.subtract(const Duration(days: 7));
}

bool _weekOver(DateTime weekStart, DateTime now) {
  final sundayEvening = weekStart.add(const Duration(days: 6, hours: 18));
  return !now.isBefore(sundayEvening);
}

class WeeklyReportService {
  WeeklyReportService({
    InsightsApiService? api,
    WeeklyReportStore? store,
    AppPrefs? prefs,
    Future<Database> Function()? database,
    Future<void> Function(String message)? notify,
  }) : _api = api ?? InsightsApiService(),
       _store = store ?? WeeklyReportStore(),
       _prefs = prefs ?? AppPrefs(),
       _database = database ?? (() => DatabaseHelper.database),
       _notify = notify ?? _defaultNotify;

  final InsightsApiService _api;
  final WeeklyReportStore _store;
  final AppPrefs _prefs;
  final Future<Database> Function() _database;
  final Future<void> Function(String message) _notify;

  static const _notificationId = 7700;

  static Future<void> _defaultNotify(String message) =>
      NotificationService.showNudge(id: _notificationId, message: message);

  /// 백그라운드 점검(하루 1회 작업에 얹는다). 이미 끝난 주의 리포트가 있으면 아무것도 안 한다.
  Future<WeeklyReport?> runIfDue({DateTime? now}) async {
    final t = now ?? DateTime.now();
    final week = dueWeekStart(t);
    final existing = await _store.get(week);
    if (existing != null && existing.isFinal) return null;
    final report = await generate(week, now: t);
    // 주중에 '지금까지 보기'로 만든 중간본(확정 아님)이 있어도 완성 알림은 보낸다 —
    // 확정본이 이미 있으면 위에서 돌아갔으므로 알림은 주마다 한 번이다.
    if (report != null && report.isFinal) {
      final l = await _l10n();
      await _notify(l.reportReadyNotification);
    }
    return report;
  }

  /// [weekStart] 주의 리포트를 만들어 저장한다(화면의 '지금까지 보기'도 이것).
  /// 기록이 하나도 없는 주는 null.
  Future<WeeklyReport?> generate(DateTime weekStart, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    final db = await _database();
    var stats = await computeWeeklyStats(db, weekStart);
    if (stats.isEmpty) return null;
    // 기분 메모는 사용자가 쓴 글이다 — 서버 동기화에 동의했을 때만 같이 보낸다.
    final consent = await _prefs.insightsServerSync();
    final payload = stats.toJson();
    if (!consent) payload['mood_notes'] = const <String>[];
    var isFinal = _weekOver(weekStart, t);
    String? summary, suggestion;
    var source = 'template';
    // 서버 문장은 한국어다. 영어 설정이면 기기 기본 문장만 쓴다.
    if ((await _prefs.languageChoice()) != 'en') {
      try {
        final r = await _api.report(payload);
        if (r != null) {
          summary = r.summary;
          suggestion = r.suggestion;
          source = 'llm';
        }
      } catch (e) {
        debugPrint('weekly report offline: $e');
        isFinal = false; // 연결되면 다음 점검에서 다시 만든다
      }
    }
    final report = WeeklyReport(
      stats: stats,
      summary: summary,
      suggestion: suggestion,
      source: source,
      isFinal: isFinal,
      createdAt: t,
    );
    await _store.save(report);
    return report;
  }

  Future<AppLocalizations> _l10n() async {
    final code = await _prefs.languageChoice();
    return lookupAppLocalizations(Locale(code == 'en' ? 'en' : 'ko'));
  }
}

/// 서버 문장이 없을 때의 기본 리포트 — 숫자에서 바로 나오는 사실만 쓴다.
({String summary, String suggestion}) templateReport(
  WeeklyStats s,
  AppLocalizations l, {
  String locale = 'ko',
}) {
  final nf = NumberFormat.decimalPattern(locale);
  String won(double v) => nf.format(v.round());
  String day(int wd) => l.weekdayShort('$wd');
  final parts = <String>[];
  if (s.expenseTotal > 0) {
    parts.add(l.reportSpent(won(s.expenseTotal)));
    final prev = s.expensePrev;
    if (prev != null && prev > 0) {
      final diff = s.expenseTotal - prev;
      if (diff.abs() >= 1000) {
        parts.add(
          diff > 0 ? l.reportSpendUp(won(diff)) : l.reportSpendDown(won(-diff)),
        );
      }
    }
    if (s.topCategories.isNotEmpty) {
      parts.add(l.reportTopCategory(s.topCategories.first.$1));
    }
  }
  if (s.tasksPlanned > 0) {
    parts.add(l.reportTasks(s.tasksPlanned, s.tasksDone));
  }
  if (s.busiestWeekday != null) {
    parts.add(l.reportBusyDay(day(s.busiestWeekday!)));
  }
  if (s.lowMoodWeekday != null) {
    parts.add(l.reportLowMoodDay(day(s.lowMoodWeekday!)));
  }

  final String suggestion;
  final rate = s.completion;
  if (s.lowMoodWeekday != null && s.lowMoodWeekday == s.busiestWeekday) {
    suggestion = l.reportSuggestBusyMood(day(s.lowMoodWeekday!));
  } else if (rate != null && rate < 0.5) {
    suggestion = l.reportSuggestSmaller;
  } else if (s.expensePrev != null &&
      s.expenseTotal > s.expensePrev! &&
      s.topCategories.isNotEmpty) {
    suggestion = l.reportSuggestSpend(s.topCategories.first.$1);
  } else {
    suggestion = l.reportSuggestKeep;
  }
  return (summary: parts.join(' '), suggestion: suggestion);
}

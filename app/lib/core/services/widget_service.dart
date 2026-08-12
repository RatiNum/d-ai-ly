import 'dart:io' show Platform;
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:home_widget/home_widget.dart';

import '../../l10n/app_localizations.dart';
import '../database/database_helper.dart';
import '../settings/app_prefs.dart';

/// Android 홈스크린 4x2 위젯 데이터 공급자.
///
/// l10n·문자열 조립을 전부 Flutter 쪽에서 끝내고 표시용 4개 키만 저장한다
/// — Kotlin(DailyWidgetProvider)이 번역을 중복 보유하지 않게 하기 위함.
/// 위젯은 부가 기능이므로 어떤 실패도 앱 흐름을 막지 않는다(best-effort).
class WidgetService {
  WidgetService._();

  // Kotlin 쪽 getString 키와 1:1 — 바꾸면 DailyWidgetProvider.kt 도 함께 수정.
  static const _kHeadline = 'widget_headline';
  static const _kNextTask = 'widget_next_task';
  static const _kSpendLine = 'widget_spend_line';
  static const _kAllDone = 'widget_all_done';

  /// 오늘 남은 태스크·다음 태스크·이번 달 지출(+예산)을 조회해 위젯을 갱신.
  static Future<void> update() async {
    // 위젯은 Android 에만 구현 — 웹/데스크톱/iOS 는 즉시 무시.
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final l = await _l10n();
      final db = await DatabaseHelper.database;
      final today = DateTime.now().toIso8601String().substring(0, 10);

      // 홈의 '오늘 할 일' 카드(today_providers)와 동일 기준: 포기 목표 제외.
      final rows = await db.rawQuery(
        '''
        SELECT t.title FROM tasks t
        JOIN goals g ON t.goal_id = g.id
        WHERE t.scheduled_date = ? AND t.is_done = 0 AND g.status != 'abandoned'
        ORDER BY t.id
        ''',
        [today],
      );
      final remaining = rows.length;
      final nextTitle =
          remaining > 0 ? (rows.first['title'] as String? ?? '') : '';

      final month = today.substring(0, 7);
      final spent =
          ((await db.rawQuery(
                    'SELECT SUM(amount) AS total FROM expenses WHERE date LIKE ?',
                    ['$month%'],
                  )).first['total']
                  as num?)
              ?.round() ??
          0;
      // category IS NULL 행이 '전체 월 예산' 단일 행(expenses_repository 규약).
      final budgetRows = await db.query(
        'budgets',
        where: 'category IS NULL',
        limit: 1,
      );
      final budget = budgetRows.isEmpty
          ? null
          : (budgetRows.first['amount'] as num?)?.round();

      await HomeWidget.saveWidgetData<String>(
        _kHeadline,
        remaining > 0 ? l.widgetTasksLeft(remaining) : l.widgetAllDone,
      );
      await HomeWidget.saveWidgetData<String>(_kNextTask, nextTitle);
      await HomeWidget.saveWidgetData<String>(
        _kSpendLine,
        budget == null
            ? l.widgetSpent(spent)
            : l.widgetSpentWithBudget(spent, budget),
      );
      await HomeWidget.saveWidgetData<String>(
        _kAllDone,
        remaining == 0 ? '1' : '0',
      );
      // applicationId(com.ratinum.daily)와 코틀린 패키지(com.ratinum.daily_app)가
      // 달라 이름만으로는 클래스 탐색이 실패하므로 완전한 이름을 함께 전달.
      await HomeWidget.updateWidget(
        name: 'DailyWidgetProvider',
        qualifiedAndroidName: 'com.ratinum.daily_app.DailyWidgetProvider',
      );
    } catch (_) {
      // 위젯 갱신 실패는 무해 — 다음 갱신 시점에 자연 복구된다.
    }
  }

  /// BuildContext 없는 호출 지점(앱 시작·프로바이더 무효화 훅)에서도
  /// 설정 화면의 언어 선택을 그대로 따르기 위한 조회.
  static Future<AppLocalizations> _l10n() async {
    final choice = await AppPrefs().languageChoice();
    final code = switch (choice) {
      'en' => 'en',
      'system' => PlatformDispatcher.instance.locale.languageCode,
      _ => 'ko',
    };
    // 미지원 언어는 lookup 이 throw 하므로 en 외에는 앱 기본값(ko)으로 수렴.
    return lookupAppLocalizations(Locale(code == 'en' ? 'en' : 'ko'));
  }
}

import 'dart:async' show Completer, Timer;
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show mapEquals, visibleForTesting;
import 'package:home_widget/home_widget.dart';

import '../../features/expenses/data/quick_money_catalog.dart';
import '../../l10n/app_localizations.dart';
import '../database/database_helper.dart';
import '../launch/widget_launch.dart';
import '../platform/platform_caps.dart';
import '../settings/app_prefs.dart';
import '../utils/date_keys.dart';

/// Android 홈스크린 4x2 위젯 데이터 공급자.
///
/// l10n·문자열 조립을 전부 Flutter 쪽에서 끝내고 표시용 키만 저장한다
/// — Kotlin(DailyWidgetProvider)이 번역을 중복 보유하지 않게 하기 위함.
/// 아래 줄 간편 입력 버튼의 문구·주소는 [widgetQuickButtons] 가 만든다.
/// 위젯은 부가 기능이므로 어떤 실패도 앱 흐름을 막지 않는다(best-effort).
class WidgetService {
  WidgetService._();

  // Kotlin 쪽 getString 키와 1:1 — 바꾸면 DailyWidgetProvider.kt 도 함께 수정.
  static const _kHeadline = 'widget_headline';
  static const _kNextTask = 'widget_next_task';
  static const _kAllDone = 'widget_all_done';
  static const _kDate = 'widget_date';
  static const _kMoneyLabel = 'widget_money_label';
  static const _kMoneyValue = 'widget_money_value';
  static const _kPercent = 'widget_percent';
  static const _kProgress = 'widget_progress'; // 0~100, -1 = 예산 미설정
  static const _kOver = 'widget_over';

  /// 짧은 사이에 몰린 갱신 요청을 한 번으로 모으는 간격. 앱 시작 때는 시작 갱신·정기
  /// 항목 생성·프로바이더 무효화가 잇달아 불러 위젯 전체 갱신이 네 번씩 돌았다.
  static const coalesceWindow = Duration(milliseconds: 500);

  static Timer? _timer;
  static Completer<void>? _waiting;
  static Future<void> _chain = Future.value();

  /// 마지막으로 위젯에 보낸 값 — 같으면 저장·위젯 방송을 건너뛴다.
  static Map<String, String>? _lastSent;

  /// 테스트가 Android 가 아닌 호스트에서 갱신 경로를 돌릴 때만 켠다.
  @visibleForTesting
  static bool? debugSupportedOverride;

  @visibleForTesting
  static void debugReset() {
    _timer?.cancel();
    _timer = null;
    _waiting = null;
    _chain = Future.value();
    _lastSent = null;
  }

  /// 오늘 남은 태스크·다음 태스크·이번 달 지출(+예산)을 조회해 위젯을 갱신.
  ///
  /// [coalesceWindow] 안의 요청은 한 번으로 모으고, 보낼 값이 지난번과 같으면 플랫폼
  /// 호출을 하지 않는다. 돌려준 Future 는 그 모인 갱신이 끝나면 완료된다.
  static Future<void> update() {
    // 위젯은 현재 Android 에만 구현 — 웹/데스크톱/iOS 는 즉시 무시.
    //
    // iOS 는 home_widget 이 지원하지만 **WidgetKit 확장 타깃**(별도 Xcode target +
    // App Group)이 있어야 하고, 타깃 생성은 Xcode 에서만 가능하다(project.pbxproj 를
    // 손으로 짜깁기하면 프로젝트가 깨진다). 그래서 여기서는 조용히 no-op 으로 두고,
    // 필요한 Swift 소스와 절차는 app/README 의 iOS 절에 적어 두었다.
    if (!(debugSupportedOverride ?? PlatformCaps.homeWidget)) {
      return Future.value();
    }
    final waiting = _waiting ??= Completer<void>();
    _timer?.cancel();
    _timer = Timer(coalesceWindow, () {
      _waiting = null;
      // 앞선 갱신이 아직 돌고 있으면 그 뒤에 — 겹쳐서 순서가 뒤바뀌지 않게.
      _chain = _chain.then((_) => _refresh()).whenComplete(waiting.complete);
    });
    return waiting.future;
  }

  static Future<void> _refresh() async {
    try {
      final l = await _l10n();
      final db = await DatabaseHelper.database;
      final now = DateTime.now(); // 한 스냅샷 — 월말 자정에 날짜/월이 갈리지 않게
      final today = ymd(now);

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
      final nextTitle = remaining > 0
          ? (rows.first['title'] as String? ?? '')
          : '';

      final month = ym(now); // date_keys 단일 경로 — substring 재조립 금지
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

      // 예산이 있으면 사용률을 함께 보여준다(바는 100% 상한, 숫자는 실제값).
      final ratio = (budget == null || budget <= 0)
          ? null
          : (spent / budget * 100).round();

      // 아래 줄 버튼은 간편 입력과 같은 보이는 분류 목록(순서 그대로)에서 고른다.
      final visible = resolveVisible(
        QuickMoneyKind.expense,
        await AppPrefs().quickCategories(QuickMoneyKind.expense.name),
      );

      final data = <String, String>{
        _kHeadline: remaining > 0
            ? l.widgetTasksLeft(remaining)
            : l.widgetAllDone,
        _kNextTask: nextTitle,
        _kAllDone: remaining == 0 ? '1' : '0',
        _kDate: l.dateHeaderMd(now.month, now.day),
        _kMoneyLabel: l.widgetMoneyLabel,
        _kMoneyValue: budget == null
            ? l.amountWon(spent)
            : l.widgetSpentWithBudget(spent, budget),
        _kPercent: ratio == null ? '' : l.widgetPercent(ratio),
        _kProgress: (ratio == null ? -1 : ratio.clamp(0, 100)).toString(),
        _kOver: (ratio != null && ratio > 100) ? '1' : '0',
        // 간편 입력 버튼 줄(분류 셋 + 더보기) — 문구·주소까지 여기서 만든다.
        ...widgetQuickButtons(l, visible),
      };
      // 바뀐 게 없으면 저장과 위젯 방송을 건너뛰고, 바뀌었으면 바뀐 키만 저장한다.
      if (mapEquals(data, _lastSent)) return;
      final last = _lastSent;
      for (final e in data.entries) {
        if (last != null && last[e.key] == e.value) continue;
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      // applicationId(com.ratinum.daily)와 코틀린 패키지(com.ratinum.daily_app)가
      // 달라 이름만으로는 클래스 탐색이 실패하므로 완전한 이름을 함께 전달.
      await HomeWidget.updateWidget(
        name: 'DailyWidgetProvider',
        qualifiedAndroidName: 'com.ratinum.daily_app.DailyWidgetProvider',
      );
      _lastSent = data;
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

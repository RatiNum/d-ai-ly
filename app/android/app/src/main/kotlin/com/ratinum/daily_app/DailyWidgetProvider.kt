package com.ratinum.daily_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

// 문자열 조립·l10n 은 Flutter(WidgetService)가 끝낸다.
// 여기서는 저장된 키를 그대로 표시만 해 번역 이중 관리를 피한다.
class DailyWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.daily_widget).apply {
                // 첫 실행 전(데이터 미저장)에는 안내 문구로 빈 카드를 피한다.
                val headline = widgetData.getString("widget_headline", null)
                    ?: context.getString(R.string.daily_widget_default_headline)
                setTextViewText(R.id.daily_widget_headline, headline)
                setTextViewText(
                    R.id.daily_widget_date,
                    widgetData.getString("widget_date", "") ?: "",
                )

                val next = widgetData.getString("widget_next_task", "") ?: ""
                val allDone = widgetData.getString("widget_all_done", "0") == "1"
                setTextViewText(R.id.daily_widget_next_task, next)
                // 전부 완료면 '다음 태스크' 줄을 통째로 숨겨 여백을 살린다.
                setViewVisibility(
                    R.id.daily_widget_next_task,
                    if (allDone || next.isEmpty()) View.GONE else View.VISIBLE,
                )

                // 예산 블록: 값이 없으면(미설정/미집계) 통째로 숨긴다.
                val moneyValue = widgetData.getString("widget_money_value", "") ?: ""
                setViewVisibility(
                    R.id.daily_widget_money,
                    if (moneyValue.isEmpty()) View.GONE else View.VISIBLE,
                )
                setTextViewText(
                    R.id.daily_widget_money_label,
                    widgetData.getString("widget_money_label", "") ?: "",
                )

                val progress = widgetData.getString("widget_progress", "-1")
                    ?.toIntOrNull() ?: -1
                val over = widgetData.getString("widget_over", "0") == "1"
                val percent = widgetData.getString("widget_percent", "") ?: ""

                // 초과 강조(금액·비율·바)는 색만 다른 뷰를 가시성으로 전환한다 —
                // 색을 코드로 지정하면 앱 프로세스 설정으로 굳어 런처의 다크 모드와
                // 어긋난다(레이아웃의 리소스 참조는 런처가 렌더 시 해석).
                setTextViewText(R.id.daily_widget_money_value, moneyValue)
                setTextViewText(R.id.daily_widget_money_value_over, moneyValue)
                setTextViewText(R.id.daily_widget_percent, percent)
                setTextViewText(R.id.daily_widget_percent_over, percent)
                setViewVisibility(
                    R.id.daily_widget_money_value,
                    if (over) View.GONE else View.VISIBLE,
                )
                setViewVisibility(
                    R.id.daily_widget_money_value_over,
                    if (over) View.VISIBLE else View.GONE,
                )
                setViewVisibility(
                    R.id.daily_widget_percent,
                    if (over || percent.isEmpty()) View.GONE else View.VISIBLE,
                )
                setViewVisibility(
                    R.id.daily_widget_percent_over,
                    if (over && percent.isNotEmpty()) View.VISIBLE else View.GONE,
                )

                // 예산 미설정이면 진행 바 자체가 의미 없으므로 둘 다 숨긴다.
                val barId = if (over) {
                    R.id.daily_widget_progress_over
                } else {
                    R.id.daily_widget_progress
                }
                val hiddenBarId = if (over) {
                    R.id.daily_widget_progress
                } else {
                    R.id.daily_widget_progress_over
                }
                setViewVisibility(hiddenBarId, View.GONE)
                setViewVisibility(
                    barId,
                    if (progress < 0) View.GONE else View.VISIBLE,
                )
                if (progress >= 0) {
                    setProgressBar(barId, 100, progress.coerceIn(0, 100), false)
                }

                // 위젯 탭 → 앱 실행
                setOnClickPendingIntent(
                    R.id.daily_widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

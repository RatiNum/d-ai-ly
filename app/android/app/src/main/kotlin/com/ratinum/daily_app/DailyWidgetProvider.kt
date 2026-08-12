package com.ratinum.daily_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

// 문자열 조립·l10n 은 Flutter(WidgetService)가 끝낸다.
// 여기서는 저장된 4개 키를 그대로 표시만 해 번역 이중 관리를 피한다.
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

                val next = widgetData.getString("widget_next_task", "") ?: ""
                val allDone = widgetData.getString("widget_all_done", "0") == "1"
                setTextViewText(R.id.daily_widget_next_task, next)
                // 전부 완료면 '다음 태스크' 줄을 통째로 숨겨 여백을 살린다.
                setViewVisibility(
                    R.id.daily_widget_next_task,
                    if (allDone || next.isEmpty()) View.GONE else View.VISIBLE,
                )

                val spend = widgetData.getString("widget_spend_line", "") ?: ""
                setTextViewText(R.id.daily_widget_spend_line, spend)
                setViewVisibility(
                    R.id.daily_widget_spend_line,
                    if (spend.isEmpty()) View.GONE else View.VISIBLE,
                )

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

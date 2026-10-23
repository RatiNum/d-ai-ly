package com.ratinum.daily_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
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
            bindQuickRow(
                context,
                views,
                widgetData,
                hasRoomForQuickRow(appWidgetManager.getAppWidgetOptions(widgetId)),
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    // ── 간편 입력 버튼 줄 ────────────────────────────────────────────
    // 보이는 지출 분류 앞의 셋 + 더보기. 누르면 daily://quick?kind=expense&category=…
    // 주소로 앱을 켜고, 앱(WidgetLaunch)이 그 분류의 금액 단계로 간편 입력을 연다.

    // 크기를 바꾸면(늘이거나 줄이면) 버튼 줄을 넣을지 다시 정한다.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle?,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(
            context,
            appWidgetManager,
            intArrayOf(appWidgetId),
            HomeWidgetPlugin.getData(context),
        )
    }

    // 문구·주소는 WidgetService 가 만든다(widget_quick{0..3}_{text,desc,uri}). 앱을 한 번도
    // 열지 않아 값이 없으면 줄을 통째로 숨겨 예전 모습 그대로 둔다.
    private fun bindQuickRow(
        context: Context,
        views: RemoteViews,
        widgetData: SharedPreferences,
        roomy: Boolean,
    ) {
        var shown = 0
        for (i in QUICK_BUTTONS.indices) {
            val viewId = QUICK_BUTTONS[i]
            val text = widgetData.getString("widget_quick${i}_text", "") ?: ""
            val uri = widgetData.getString("widget_quick${i}_uri", "") ?: ""
            if (text.isEmpty() || uri.isEmpty()) {
                views.setViewVisibility(viewId, View.GONE)
                continue
            }
            shown++
            views.setViewVisibility(viewId, View.VISIBLE)
            views.setTextViewText(viewId, text)
            views.setContentDescription(
                viewId,
                widgetData.getString("widget_quick${i}_desc", text) ?: text,
            )
            // 주소(data)가 버튼마다 달라 PendingIntent 도 버튼마다 따로 잡힌다.
            views.setOnClickPendingIntent(
                viewId,
                HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse(uri),
                ),
            )
        }
        views.setViewVisibility(
            R.id.daily_widget_quick,
            if (roomy && shown > 0) View.VISIBLE else View.GONE,
        )
    }

    // 2칸보다 낮게 줄인 위젯에서는 버튼 줄을 빼서 위의 요약이 잘리지 않게 한다. 세로 화면의
    // 높이가 MAX_HEIGHT 이고, 값을 주지 않는 런처(0)에서는 넣는다.
    private fun hasRoomForQuickRow(options: Bundle?): Boolean {
        val height = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0) ?: 0
        return height == 0 || height >= QUICK_ROW_MIN_HEIGHT_DP
    }

    companion object {
        private val QUICK_BUTTONS = intArrayOf(
            R.id.daily_widget_quick0,
            R.id.daily_widget_quick1,
            R.id.daily_widget_quick2,
            R.id.daily_widget_quick3,
        )

        // 요약(머리·오늘 할 일·예산 블록) 아래에 버튼 줄(약 44dp)까지 들어가는 높이.
        private const val QUICK_ROW_MIN_HEIGHT_DP = 170
    }
}

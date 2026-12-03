package com.example.ingress_cell_score

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

class CellScoreWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId)
    }

    companion object {
        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val snapshotJson = prefs.getString("flutter.widget_snapshot", null)
            val chartPath = prefs.getString("flutter.widget_chart_path", null)

            var cellName = "Ingress Cell Score"
            var enlScore = "-"
            var resScore = "-"
            var diffStr = "Differenz: -"
            var checkpointsInfo = "Checkpoints: -"
            var isDemo = false

            if (snapshotJson != null) {
                try {
                    val json = JSONObject(snapshotJson)
                    cellName = json.optString("cellName", "Ingress Cell Score")
                    val enl = json.optInt("enlightened", -1)
                    val res = json.optInt("resistance", -1)
                    val diff = json.optInt("difference", 0)
                    if (enl >= 0) enlScore = enl.toString()
                    if (res >= 0) resScore = res.toString()
                    diffStr = if (diff > 0) "ENL +$diff" else if (diff < 0) "RES +${-diff}" else "Gleichstand"
                    isDemo = json.optBoolean("isDemo", false)

                    val history = json.optJSONArray("history")
                    if (history != null) {
                        checkpointsInfo = "Checkpoints: ${history.length()} / 35"
                    }
                } catch (e: Exception) {
                    cellName = "Fehler beim Laden"
                }
            }

            val options = appWidgetManager.getAppWidgetOptions(appWidgetId) as? Bundle
            val minWidth: Int = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250) ?: 250
            val minHeight: Int = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110) ?: 110

            val layoutId: Int = when {
                minWidth < 180 || minHeight < 90 -> R.layout.cell_score_widget_small
                minWidth >= 300 || minHeight >= 160 -> R.layout.cell_score_widget_large
                else -> R.layout.cell_score_widget_medium
            }

            val views = RemoteViews(context.packageName, layoutId)
            views.setTextViewText(R.id.widget_cell_name, cellName)
            views.setTextViewText(R.id.widget_enl_score, enlScore)
            views.setTextViewText(R.id.widget_res_score, resScore)
            views.setTextViewText(R.id.widget_diff, diffStr)

            try {
                views.setTextViewText(R.id.widget_checkpoints_info, checkpointsInfo)
            } catch (_: Exception) {}

            try {
                views.setViewVisibility(
                    R.id.widget_demo_badge,
                    if (isDemo) View.VISIBLE else View.GONE
                )
            } catch (_: Exception) {}

            if (chartPath != null) {
                val bitmap = BitmapFactory.decodeFile(chartPath)
                if (bitmap != null) {
                    try {
                        views.setImageViewBitmap(R.id.widget_chart_image, bitmap)
                        views.setViewVisibility(R.id.widget_chart_image, View.VISIBLE)
                    } catch (_: Exception) {}
                } else {
                    try {
                        views.setViewVisibility(R.id.widget_chart_image, View.GONE)
                    } catch (_: Exception) {}
                }
            } else {
                try {
                    views.setViewVisibility(R.id.widget_chart_image, View.GONE)
                } catch (_: Exception) {}
            }

            val intent = Intent(context, MainActivity::class.java)
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_cell_name, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}

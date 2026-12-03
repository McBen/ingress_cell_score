package com.example.ingress_cell_score

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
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
                } catch (e: Exception) {
                    cellName = "Fehler beim Laden"
                }
            }

            val views = RemoteViews(context.packageName, R.layout.cell_score_widget_layout)
            views.setTextViewText(R.id.widget_cell_name, cellName)
            views.setTextViewText(R.id.widget_enl_score, enlScore)
            views.setTextViewText(R.id.widget_res_score, resScore)
            views.setTextViewText(R.id.widget_diff, diffStr)
            views.setViewVisibility(
                R.id.widget_demo_badge,
                if (isDemo) View.VISIBLE else View.GONE
            )

            if (chartPath != null) {
                val bitmap = BitmapFactory.decodeFile(chartPath)
                if (bitmap != null) {
                    views.setImageViewBitmap(R.id.widget_chart_image, bitmap)
                    views.setViewVisibility(R.id.widget_chart_image, View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.widget_chart_image, View.GONE)
                }
            } else {
                views.setViewVisibility(R.id.widget_chart_image, View.GONE)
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

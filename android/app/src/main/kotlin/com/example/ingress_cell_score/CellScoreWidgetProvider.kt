package com.example.ingress_cell_score

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import android.app.AlarmManager
import android.text.format.DateFormat
import java.util.Date

open class CellScoreWidgetProvider : AppWidgetProvider() {
    open fun getLayoutId(): Int = R.layout.cell_score_widget_medium

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            updateAppWidget(context, appWidgetManager, appWidgetId, layoutFor(options))
        }

        val next = (System.currentTimeMillis() / CHECKPOINT_MS + 1) * CHECKPOINT_MS
        context.getSystemService(AlarmManager::class.java)
            .set(AlarmManager.RTC, next + 1000, refreshIntent(context, appWidgetIds))
    }

    override fun onDisabled(context: Context) {
        // Letztes Widget dieser Größe entfernt: Alarm abbestellen
        context.getSystemService(AlarmManager::class.java)
            .cancel(refreshIntent(context, intArrayOf()))
    }

    private fun refreshIntent(context: Context, ids: IntArray): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, javaClass)
                .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    private fun layoutFor(options: Bundle): Int {
        val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        return when {
            minWidth == 0 && minHeight == 0 -> getLayoutId()
            minHeight >= 200 || minWidth >= 260 -> R.layout.cell_score_widget_large
            minHeight >= 110 || minWidth >= 160 -> R.layout.cell_score_widget_medium
            else -> R.layout.cell_score_widget_small
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId, layoutFor(newOptions))
    }

    companion object {
        private const val TAG = "CellScoreWidget"
        const val CHECKPOINT_MS = 5L * 3600L * 1000L

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            layoutId: Int = R.layout.cell_score_widget_medium
        ) {
            val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            var specificCellId = prefs.getString("widget_cell_id_$appWidgetId", null)
            val globalCellId = flutterPrefs.getString("flutter.selected_cell_name", "NR02-GOLF-12") ?: "NR02-GOLF-12"

            if (specificCellId == null) {
                specificCellId = globalCellId
                prefs.edit().putString("widget_cell_id_$appWidgetId", specificCellId).commit()
            }

            var snapshotJson = prefs.getString("widget_snapshot_$appWidgetId", null)
            var chartPath = prefs.getString("widget_chart_path_$appWidgetId", null)

            // Only fallback to global snapshot if this widget's cell matches the global app cell
            if (snapshotJson == null && specificCellId == globalCellId) {
                snapshotJson = prefs.getString("widget_snapshot", null) ?: flutterPrefs.getString("flutter.widget_snapshot", null)
                chartPath = prefs.getString("widget_chart_path", null) ?: flutterPrefs.getString("flutter.widget_chart_path", null)

                if (snapshotJson != null) {
                    prefs.edit().putString("widget_snapshot_$appWidgetId", snapshotJson).commit()
                }
                if (chartPath != null) {
                    prefs.edit().putString("widget_chart_path_$appWidgetId", chartPath).commit()
                }
            }

            Log.d(TAG, "updateAppWidget [$appWidgetId, cell=$specificCellId]: snapshotJson=$snapshotJson, chartPath=$chartPath")

            var cellName = specificCellId
            var enlScore = "-"
            var resScore = "-"
            var diffStr = "Differenz: -"
            var checkpointsInfo = "Checkpoints: -"
            var isDemo = false

            if (snapshotJson != null) {
                try {
                    val json = JSONObject(snapshotJson)
                    val snapshotCellName = json.optString("cellName", "")
                    // Only use snapshot cellName if it matches specificCellId or if specificCellId is global
                    if (snapshotCellName.isNotEmpty() && (snapshotCellName == specificCellId || specificCellId == globalCellId)) {
                        cellName = snapshotCellName
                    }
                    val enl = json.optInt("enlightened", -1)
                    val res = json.optInt("resistance", -1)
                    val diff = json.optInt("difference", 0)
                    if (enl >= 0) enlScore = enl.toString()
                    if (res >= 0) resScore = res.toString()
                    diffStr = if (diff > 0) "ENL +$diff" else if (diff < 0) "RES +${-diff}" else "Gleichstand"
                    isDemo = json.optBoolean("isDemo", false)

                    val cycleId = json.optInt("cycleId", -1)
                    val history = json.optJSONArray("history")
                    val historyCount = history?.length() ?: 0

                    if (cycleId != -1) {
                            val startsAtMs = cycleId * 175L * 3600L * 1000L
                            val nowMs = System.currentTimeMillis()
                            val nextCp =
                                (1..35).firstOrNull { startsAtMs + it * CHECKPOINT_MS > nowMs }

                            checkpointsInfo = if (nextCp != null) {
                                val time = DateFormat.getTimeFormat(context)
                                    .format(Date(startsAtMs + nextCp * CHECKPOINT_MS))
                                "CP $nextCp um $time ($historyCount/35)"
                            } else {
                                "Checkpoints: $historyCount / 35 (Beendet)"
                            }
                    } else if (history != null) {
                        checkpointsInfo = "Checkpoints: $historyCount / 35"
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error parsing snapshotJson", e)
                }
            }

            // Ensure cellName always reflects specificCellId for instance widgets
            if (specificCellId != null) {
                cellName = specificCellId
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
                    } catch (e: Exception) {
                        Log.e(TAG, "Error setting chart bitmap", e)
                    }
                } else {
                    try {
                        views.setViewVisibility(R.id.widget_chart_image, View.GONE)
                    } catch (_: Exception) {}
                }
            } else {
                // For widgets without chart generated yet, hide chart image
                try {
                    views.setViewVisibility(R.id.widget_chart_image, View.GONE)
                } catch (_: Exception) {}
            }

            val intent = Intent(context, WidgetConfigActivity::class.java)
            intent.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            val pendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_cell_name, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}

class CellSmallWidgetProvider : CellScoreWidgetProvider() {
    override fun getLayoutId(): Int = R.layout.cell_score_widget_small
}

class CellMediumWidgetProvider : CellScoreWidgetProvider() {
    override fun getLayoutId(): Int = R.layout.cell_score_widget_medium
}

class CellLargeWidgetProvider : CellScoreWidgetProvider() {
    override fun getLayoutId(): Int = R.layout.cell_score_widget_large
}

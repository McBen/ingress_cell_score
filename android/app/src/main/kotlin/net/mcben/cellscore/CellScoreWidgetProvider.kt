package net.mcben.cellscore

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import java.text.SimpleDateFormat
import java.util.Date

/**
 * The one and only widget. Its layout follows the widget's size: one row tall
 * shows the compact layout, anything taller the medium layout. Resizing a widget
 * switches between them in both directions (see [layoutFor]).
 */
class CellScoreWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            updateAppWidget(context, appWidgetManager, appWidgetId, layoutFor(options))
        }

        // Checkpoint alarm + background refresh, see WidgetRefresh
        WidgetRefresh.ensureScheduled(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        // Forget removed widgets so they are no longer synced / fetched
        val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        val ids = readWidgetIds(prefs)
        val edit = prefs.edit()
        for (id in appWidgetIds) {
            ids.remove(id.toString())
            edit.remove("widget_cell_id_$id")
            edit.remove("widget_snapshot_$id")
            edit.remove("widget_chart_path_$id")
        }
        edit.putString(WIDGET_IDS_KEY, ids.joinToString(",")).apply()
    }

    override fun onDisabled(context: Context) {
        // Last widget removed: cancels the alarm
        WidgetRefresh.ensureScheduled(context)
    }

    private fun layoutFor(options: Bundle): Int {
        // Height as reported by the launcher in dp; 0 while it is still unknown
        val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        return if (minHeight in 1 until COMPACT_MAX_HEIGHT_DP) {
            R.layout.cell_score_widget_small
        } else {
            R.layout.cell_score_widget_medium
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

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == Intent.ACTION_CONFIGURATION_CHANGED) {
            val appWidgetManager = AppWidgetManager.getInstance(context)
            val appWidgetIds = appWidgetManager.getAppWidgetIds(
                android.content.ComponentName(context, CellScoreWidgetProvider::class.java)
            )
            for (appWidgetId in appWidgetIds) {
                val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
                updateAppWidget(context, appWidgetManager, appWidgetId, layoutFor(options))
            }
        }
    }

    companion object {
        private const val TAG = "CellScoreWidget"
        const val CHECKPOINT_MS = 5L * 3600L * 1000L
        private const val CHECKPOINT_COUNT = 35
        private const val WIDGET_IDS_KEY = "configured_widget_ids"

        private fun readWidgetIds(prefs: SharedPreferences): MutableSet<String> =
            prefs.getString(WIDGET_IDS_KEY, "").orEmpty()
                .split(',').map { it.trim() }.filter { it.isNotEmpty() }.toMutableSet()

        /** Makes sure the Dart side (WidgetSyncService) knows this widget. */
        private fun registerWidgetId(prefs: SharedPreferences, id: Int) {
            val ids = readWidgetIds(prefs)
            if (ids.add(id.toString())) {
                prefs.edit().putString(WIDGET_IDS_KEY, ids.joinToString(",")).apply()
            }
        }
        private const val CYCLE_MS = CHECKPOINT_COUNT * CHECKPOINT_MS

        /** Higher = newer: cycle first, then number of recorded checkpoints. */
        private fun snapshotRank(json: String): Long = try {
            val o = JSONObject(json)
            o.optLong("cycleId", -1L) * 100L + (o.optJSONArray("history")?.length() ?: 0)
        } catch (_: Exception) {
            -1L
        }

        // Compact (one-row) layout thresholds, in dp as reported by the launcher
        private const val COMPACT_MAX_HEIGHT_DP = 90
        private const val COMPACT_CHECKPOINT_MIN_DP = 150 // ~3 cells
        private const val COMPACT_CHART_MIN_WIDTH_DP = 48f // hide the sparkline below this width
        private const val COMPACT_PADDING_DP = 28f // 2 x 14dp, see cell_score_widget_small.xml
        private const val COMPACT_CHART_HEIGHT_DP = 22f // same as the ImageView height
        private const val COMPACT_CHART_MARGIN_DP = 16f // 2 x 8dp around the sparkline

        /** IITC's signature yellow */
        private val COLOR_IITC_YELLOW = Color.parseColor("#FFFFCE00")

        private val COLOR_ENL = Color.parseColor("#FF00FF66")
        private val COLOR_RES = Color.parseColor("#FF00CCFF")
        private val COLOR_MUTED = Color.parseColor("#FF9E9E9E")

        /** 123456 -> "123k", 1234567 -> "1.2M" */
        private fun formatCompact(n: Int): String = when {
            n >= 1_000_000 -> String.format(Locale.getDefault(), "%.1fM", n / 1_000_000.0)
            n >= 1_000 -> "${n / 1_000}k"
            else -> n.toString()
        }

        /**
         * Minimal chart: ENL and RES lines only, transparent background, no axes.
         * X positions follow the checkpoint index (35 points), like the big chart.
         */
        private fun sparkline(history: JSONArray, widthPx: Int, heightPx: Int, strokePx: Float): Bitmap? {
            val n = history.length()
            if (n < 2) return null

            var min = Long.MAX_VALUE
            var max = Long.MIN_VALUE
            for (i in 0 until n) {
                val row = history.optJSONArray(i) ?: continue
                for (col in 1..2) {
                    val v = row.optLong(col, -1)
                    if (v < 0) continue
                    if (v < min) min = v
                    if (v > max) max = v
                }
            }
            if (min == Long.MAX_VALUE) return null
            val range = if (max > min) (max - min).toFloat() else 1f

            val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)

            fun drawSeries(col: Int, color: Int) {
                val path = Path()
                var started = false
                for (i in 0 until n) {
                    val row = history.optJSONArray(i) ?: continue
                    val v = row.optLong(col, -1)
                    if (v < 0) continue
                    val x = i / (CHECKPOINT_COUNT - 1f) * widthPx
                    val y = heightPx - strokePx - (v - min) / range * (heightPx - 2 * strokePx)
                    if (!started) {
                        path.moveTo(x, y)
                        started = true
                    } else {
                        path.lineTo(x, y)
                    }
                }
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = strokePx
                    strokeCap = Paint.Cap.ROUND
                    strokeJoin = Paint.Join.ROUND
                    this.color = color
                }
                canvas.drawPath(path, paint)
            }

            drawSeries(1, COLOR_ENL)
            drawSeries(2, COLOR_RES)
            return bitmap
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            layoutId: Int = R.layout.cell_score_widget_medium
        ) {
            val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            var specificCellId = prefs.getString("widget_cell_id_$appWidgetId", null)
            val storedGlobalCellId = flutterPrefs.getString("flutter.selected_cell_name", null)
            val globalCellId = storedGlobalCellId ?: "NR02-GOLF-12"

            if (specificCellId == null) {
                specificCellId = globalCellId
                // On the very first start the app has no selected cell yet. Show the
                // default, but do not pin the widget to it: it follows the app's cell
                // until one exists, instead of staying on the placeholder forever.
                if (storedGlobalCellId != null) {
                    prefs.edit().putString("widget_cell_id_$appWidgetId", specificCellId).commit()
                }
            }

            registerWidgetId(prefs, appWidgetId)

            var snapshotJson = prefs.getString("widget_snapshot_$appWidgetId", null)
            var chartPath = prefs.getString("widget_chart_path_$appWidgetId", null)

            // Snapshot of a different cell (widget was re-assigned): do not show it
            if (snapshotJson != null) {
                val snapshotCell = try {
                    JSONObject(snapshotJson).optString("cellName", "")
                } catch (_: Exception) {
                    ""
                }
                if (snapshotCell.isNotEmpty() && !snapshotCell.equals(specificCellId, ignoreCase = true)) {
                    snapshotJson = null
                    chartPath = null
                }
            }

            // Use the app's global snapshot if this widget has none, or if the global one is
            // newer (higher cycle, or same cycle with more checkpoints). Only for the app's cell.
            if (specificCellId == globalCellId) {
                val globalJson = prefs.getString("widget_snapshot", null)
                    ?: flutterPrefs.getString("flutter.widget_snapshot", null)
                if (globalJson != null &&
                    (snapshotJson == null || snapshotRank(globalJson) > snapshotRank(snapshotJson))
                ) {
                    snapshotJson = globalJson
                    chartPath = prefs.getString("widget_chart_path", null)
                        ?: flutterPrefs.getString("flutter.widget_chart_path", null)
                                ?: chartPath

                    prefs.edit().putString("widget_snapshot_$appWidgetId", globalJson).commit()
                    if (chartPath != null) {
                        prefs.edit().putString("widget_chart_path_$appWidgetId", chartPath).commit()
                    }
                }
            }

            Log.d(TAG, "updateAppWidget [$appWidgetId, cell=$specificCellId]: snapshotJson=$snapshotJson, chartPath=$chartPath")

            var cellName = specificCellId
            var enlScore = "-"
            var resScore = "-"
            var diffStr = "Differenz: -"
            var checkpointsInfo = "Checkpoints: -"
            var isDemo = false

            // Compact (one-row) layout
            val compact = layoutId == R.layout.cell_score_widget_small
            var leadText = "-"
            var leadColor = COLOR_MUTED
            var historyArray: JSONArray? = null

            // The current cycle and its next checkpoint come from the clock, never from the
            // snapshot: a stale snapshot must not change which cycle the widget describes.
            val nowMs = System.currentTimeMillis()
            val currentCycleId = nowMs / CYCLE_MS
            val currentCycleStartMs = currentCycleId * CYCLE_MS
            val nextCp = (1..CHECKPOINT_COUNT).first { currentCycleStartMs + it * CHECKPOINT_MS > nowMs }
            // Always 24 h, regardless of the system clock setting
            val nextCpTime = SimpleDateFormat("HH:mm", Locale.getDefault())
                .format(Date(currentCycleStartMs + nextCp * CHECKPOINT_MS))
            var compactCheckpoint = "CP $nextCp\n$nextCpTime"
            checkpointsInfo = "CP $nextCp um $nextCpTime (-/35)"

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
                    leadText = when {
                        diff > 0 -> "ENL +${formatCompact(diff)}"
                        diff < 0 -> "RES +${formatCompact(-diff)}"
                        else -> "Gleichstand"
                    }
                    leadColor = when {
                        diff > 0 -> COLOR_ENL
                        diff < 0 -> COLOR_RES
                        else -> COLOR_MUTED
                    }

                    val snapshotCycleId = json.optLong("cycleId", -1L)
                    val history = json.optJSONArray("history")
                    // Snapshot of an earlier cycle: its scores are old, mark them as such
                    val outdated = snapshotCycleId != -1L && snapshotCycleId < currentCycleId

                    if (outdated) {
                        diffStr += " (alt)"
                        leadText += " (alt)"
                        leadColor = COLOR_MUTED
                    } else {
                        historyArray = history
                        val historyCount = history?.length()
                        checkpointsInfo = "CP $nextCp um $nextCpTime (${historyCount ?: "-"}/35)"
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

            val isNightMode = (context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) == android.content.res.Configuration.UI_MODE_NIGHT_YES
            val bgColor = if (isNightMode) Color.parseColor("#121212") else Color.parseColor("#FFFFFF")
            val primaryTextColor = if (isNightMode) Color.WHITE else Color.parseColor("#1F2937")
            val mutedTextColor = if (isNightMode) Color.parseColor("#AAAAAA") else Color.parseColor("#57606A")

            views.setInt(R.id.widget_root, "setBackgroundColor", bgColor)
            views.setTextColor(R.id.widget_enl_score, primaryTextColor)
            views.setTextColor(R.id.widget_res_score, primaryTextColor)
            views.setTextColor(R.id.widget_diff, mutedTextColor)
            views.setTextColor(R.id.widget_checkpoints_info, mutedTextColor)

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

            // The compact layout draws its own sparkline below
            if (!compact && chartPath != null) {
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

            if (compact) {
                val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
                val widgetWidthDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
                    .takeIf { it > 0 } ?: 250
                val showCheckpoint = widgetWidthDp >= COMPACT_CHECKPOINT_MIN_DP

                // The sparkline fills whatever the name and checkpoint columns leave free
                val nameColumnDp = (maxOf(cellName?.length ?: 0, leadText.length) * 7f).coerceIn(48f, 130f)
                val checkpointColumnDp = if (showCheckpoint) 48f else 0f
                val chartWidthDp = widgetWidthDp - COMPACT_PADDING_DP - nameColumnDp -
                        checkpointColumnDp - COMPACT_CHART_MARGIN_DP
                val chartHeightDp = COMPACT_CHART_HEIGHT_DP
                val showChart = chartWidthDp >= COMPACT_CHART_MIN_WIDTH_DP

                views.setTextColor(R.id.widget_cell_name, COLOR_IITC_YELLOW)
                views.setTextViewText(R.id.widget_diff, leadText)
                views.setTextColor(R.id.widget_diff, leadColor)
                views.setTextViewText(R.id.widget_checkpoints_info, compactCheckpoint)
                views.setTextColor(R.id.widget_checkpoints_info, mutedTextColor)
                views.setViewVisibility(
                    R.id.widget_checkpoints_info,
                    if (showCheckpoint) View.VISIBLE else View.GONE
                )

                val density = context.resources.displayMetrics.density
                val history = historyArray
                val spark = if (showChart && history != null) {
                    sparkline(
                        history,
                        (chartWidthDp * density).toInt(),
                        (chartHeightDp * density).toInt(),
                        1.5f * density
                    )
                } else null
                if (spark != null) {
                    views.setImageViewBitmap(R.id.widget_chart_image, spark)
                    views.setViewVisibility(R.id.widget_chart_image, View.VISIBLE)
                } else {
                    // INVISIBLE (not GONE): keeps the middle area so the checkpoint stays on the right
                    views.setViewVisibility(R.id.widget_chart_image, View.INVISIBLE)
                }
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
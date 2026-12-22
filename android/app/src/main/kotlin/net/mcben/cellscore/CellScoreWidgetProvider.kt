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
import android.graphics.Paint
import android.graphics.Path
import android.net.Uri
import android.os.Bundle
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.AlignmentSpan
import android.text.style.ForegroundColorSpan
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.util.Locale
import java.text.SimpleDateFormat
import java.util.Date

/**
 * The one and only widget. Its layout follows the widget's size: one row tall
 * shows the compact layout, taller the medium layout (which grows with the widget).
 * Resizing a widget switches between them in both directions (see [layoutFor]).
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

        // Layout thresholds, in dp as reported by the launcher. A launcher cell is
        // roughly 70 dp, so these are the boundaries between 1/2/3 cells.
        private const val COMPACT_MAX_HEIGHT_DP = 90 // below: one row

        // Compact layout by width: 1 cell = lead only, 2 cells = + next checkpoint,
        // 3+ cells = name, sparkline, checkpoint and lead.
        private const val COMPACT_ONE_CELL_MAX_DP = 100
        private const val COMPACT_TWO_CELL_MAX_DP = 190
        private const val COMPACT_CHART_MIN_WIDTH_DP = 48f // hide the sparkline below this width
        private const val COMPACT_PADDING_DP = 28f // 2 x 14dp, see cell_score_widget_small.xml
        private const val COMPACT_CHART_MARGIN_DP = 16f // 2 x 8dp around the sparkline
        private const val COMPACT_CHECKPOINT_COLUMN_DP = 56f // text + 8dp padding
        // Insets (2 x 6dp) and padding (2 x 9dp) around the row: the sparkline fills the rest
        private const val COMPACT_VERTICAL_CHROME_DP = 30f

        // Medium layout: padding 2 x 10dp; everything except the chart needs about 160dp,
        // the chart takes whatever height the widget has beyond that.
        private const val MEDIUM_PADDING_DP = 20f
        private const val MEDIUM_CHROME_DP = 160f
        private const val MEDIUM_NO_PERCENT_LABELS_BELOW_DP = 150 // keeps the bottom row visible

        // Day/night colors live in res/values(-night)/colors.xml

        /** 123456 -> "123k", 1234567 -> "1.2M" */
        private fun formatCompact(n: Int): String {
            val nf = NumberFormat.getNumberInstance(Locale.getDefault()).apply {
                maximumFractionDigits = 1
                minimumFractionDigits = 0
            }
            return when {
                n >= 1_000_000 -> nf.format(n / 1_000_000.0) + "M"
                n >= 10_000 -> (n / 1_000).toString() + "k" // 123k
                n >= 1_000 -> nf.format(n / 1_000.0) + "k" // 1.5k
                else -> n.toString()
            }
        }

        /** Thousands separators of the current language: 1.234.567 (de) / 1,234,567 (en) */
        private fun formatGrouped(n: Long): String =
            NumberFormat.getIntegerInstance(Locale.getDefault()).format(n)

        /**
         * Minimal chart: ENL and RES lines only, transparent background, no axes.
         * X positions follow the checkpoint index (35 points), like the big chart.
         */
        private fun sparkline(
            history: JSONArray,
            widthPx: Int,
            heightPx: Int,
            strokePx: Float,
            enlColor: Int,
            resColor: Int,
            gridColor: Int = 0,
            dotRadiusPx: Float = 0f,
            lastDotRadiusPx: Float = 0f,
            ringColor: Int = 0
        ): Bitmap? {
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

            // The line stays 6% away from the top and bottom edge
            val pad = maxOf(strokePx, lastDotRadiusPx + strokePx) + heightPx * 0.06f
            // Keep the last dot inside the bitmap on the right as well
            val padX = maxOf(strokePx, lastDotRadiusPx + strokePx)

            if (gridColor != 0) {
                val gridPaint = Paint().apply {
                    this.color = gridColor
                    strokeWidth = maxOf(1f, strokePx / 2f)
                }
                canvas.drawLine(0f, heightPx / 2f, widthPx.toFloat(), heightPx / 2f, gridPaint)
            }

            fun drawSeries(col: Int, color: Int) {
                val path = Path()
                var started = false
                for (i in 0 until n) {
                    val row = history.optJSONArray(i) ?: continue
                    val v = row.optLong(col, -1)
                    if (v < 0) continue
                    val x = padX + i / (CHECKPOINT_COUNT - 1f) * (widthPx - 2 * padX)
                    val y = heightPx - pad - (v - min) / range * (heightPx - 2 * pad)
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

                // Node markers like the chart in the app: small dots, a larger one with a
                // ring (background color) on the latest value
                if (dotRadiusPx > 0f) {
                    val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        style = Paint.Style.FILL
                        this.color = color
                    }
                    var lastX = 0f
                    var lastY = 0f
                    var any = false
                    for (i in 0 until n) {
                        val row = history.optJSONArray(i) ?: continue
                        val v = row.optLong(col, -1)
                        if (v < 0) continue
                        lastX = padX + i / (CHECKPOINT_COUNT - 1f) * (widthPx - 2 * padX)
                        lastY = heightPx - pad - (v - min) / range * (heightPx - 2 * pad)
                        any = true
                        if (i < n - 1) canvas.drawCircle(lastX, lastY, dotRadiusPx, dotPaint)
                    }
                    if (any) {
                        if (ringColor != 0) {
                            val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                                style = Paint.Style.FILL
                                this.color = ringColor
                            }
                            canvas.drawCircle(lastX, lastY, lastDotRadiusPx + strokePx, ring)
                        }
                        canvas.drawCircle(lastX, lastY, lastDotRadiusPx, dotPaint)
                    }
                }
            }

            drawSeries(1, enlColor)
            drawSeries(2, resColor)
            return bitmap
        }

        /** Change of each faction since the previous checkpoint (ENL, RES), or null. */
        private fun lastDeltas(history: JSONArray?): Pair<Long, Long>? {
            if (history == null || history.length() < 2) return null
            val prev = history.optJSONArray(history.length() - 2) ?: return null
            val last = history.optJSONArray(history.length() - 1) ?: return null
            val prevEnl = prev.optLong(1, -1)
            val prevRes = prev.optLong(2, -1)
            val lastEnl = last.optLong(1, -1)
            val lastRes = last.optLong(2, -1)
            if (prevEnl < 0 || prevRes < 0 || lastEnl < 0 || lastRes < 0) return null
            return Pair(lastEnl - prevEnl, lastRes - prevRes)
        }

        /** "(+1k)", "(-2k)", "(±0)" */
        private fun formatDelta(d: Long): String = when {
            d > 0 -> "(+${formatCompact(d.toInt())})"
            d < 0 -> "(-${formatCompact((-d).toInt())})"
            else -> "(±0)"
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            layoutId: Int = R.layout.cell_score_widget_medium
        ) {
            val colEnl = context.getColor(R.color.cs_enlightened)
            val colRes = context.getColor(R.color.cs_resistance)
            val colMuted = context.getColor(R.color.cs_muted)
            val colCellName = context.getColor(R.color.cs_cellname)
            val colText = context.getColor(R.color.cs_text)
            val colWidgetBg = context.getColor(R.color.cs_widget_bg)
            val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            val labelTie = prefs.getString("label_tie", null)
                ?: flutterPrefs.getString("flutter.label_tie", null)
                ?: "Tie"
            val labelDiff = prefs.getString("label_diff", null)
                ?: flutterPrefs.getString("flutter.label_diff", null)
                ?: "Difference: -"
            val labelNextCp = prefs.getString("label_next_cp", null)
                ?: flutterPrefs.getString("flutter.label_next_cp", null)
                ?: "Next CP:"
            val labelCycleEnd = prefs.getString("label_cycle_end", null)
                ?: flutterPrefs.getString("flutter.label_cycle_end", null)
                ?: "Cycle-End:"
            val labelCheckpoint = prefs.getString("label_checkpoint", null)
                ?: flutterPrefs.getString("flutter.label_checkpoint", null)
                ?: "Checkpoint"
            val labelOutdated = prefs.getString("label_outdated", null)
                ?: flutterPrefs.getString("flutter.label_outdated", null)
                ?: " (old)"
            val cpFormat = prefs.getString("label_cp_format", null)
                ?: flutterPrefs.getString("flutter.label_cp_format", null)
                ?: "CP %d at %s (%s/35)"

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
            var diffStr = labelDiff
            var checkpointsInfo = "-"
            var isDemo = false

            // Compact (one-row) layout
            val compact = layoutId == R.layout.cell_score_widget_small
            var leadText = "-"
            var leadColor = colMuted
            var historyArray: JSONArray? = null
            var enlValue = -1
            var resValue = -1
            var recordedCount: Int? = null
            var leadLabel: String? = null // "ENL" / "RES"
            var leadAmount = "-" // "+1.2M"
            var leadStale = false

            // The current cycle and its next checkpoint come from the clock, never from the
            // snapshot: a stale snapshot must not change which cycle the widget describes.
            val nowMs = System.currentTimeMillis()
            val currentCycleId = nowMs / CYCLE_MS
            val currentCycleStartMs = currentCycleId * CYCLE_MS
            val nextCp = (1..CHECKPOINT_COUNT).first { currentCycleStartMs + it * CHECKPOINT_MS > nowMs }
            // Always 24 h, regardless of the system clock setting
            val nextCpTime = SimpleDateFormat("HH:mm", Locale.getDefault())
                .format(Date(currentCycleStartMs + nextCp * CHECKPOINT_MS))
            val cycleEndText = SimpleDateFormat("dd.MM. HH:mm", Locale.getDefault())
                .format(Date(currentCycleStartMs + CYCLE_MS))
            var compactCheckpoint = "CP $nextCp\n$nextCpTime"
            checkpointsInfo = String.format(Locale.getDefault(), cpFormat, nextCp, nextCpTime, "-")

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
                    enlValue = enl
                    resValue = res
                    if (enl >= 0) enlScore = formatGrouped(enl.toLong())
                    if (res >= 0) resScore = formatGrouped(res.toLong())
                    diffStr = if (diff > 0) "ENL +${formatGrouped(diff.toLong())}" else if (diff < 0) "RES +${formatGrouped(-diff.toLong())}" else labelTie
                    isDemo = json.optBoolean("isDemo", false)
                    leadText = when {
                        diff > 0 -> "ENL +${formatCompact(diff)}"
                        diff < 0 -> "RES +${formatCompact(-diff)}"
                        else -> labelTie
                    }
                    leadLabel = when {
                        diff > 0 -> "ENL"
                        diff < 0 -> "RES"
                        else -> null
                    }
                    leadAmount = when {
                        diff > 0 -> "+${formatCompact(diff)}"
                        diff < 0 -> "+${formatCompact(-diff)}"
                        else -> labelTie.replace(" ", "\n")
                    }
                    leadColor = when {
                        diff > 0 -> colEnl
                        diff < 0 -> colRes
                        else -> colMuted
                    }

                    val snapshotCycleId = json.optLong("cycleId", -1L)
                    val history = json.optJSONArray("history")
                    // Snapshot of an earlier cycle: its scores are old, mark them as such
                    val outdated = snapshotCycleId != -1L && snapshotCycleId < currentCycleId

                    if (outdated) {
                        diffStr += labelOutdated
                        leadText += labelOutdated
                        leadColor = colMuted
                        leadStale = true
                    } else {
                        historyArray = history
                        val historyCount = history?.length()
                        recordedCount = historyCount
                        checkpointsInfo = String.format(Locale.getDefault(), cpFormat, nextCp, nextCpTime, historyCount?.toString() ?: "-")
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
            // Background opacity (app setting "Widget-Transparenz"), applies to both layouts
            val opacityPct = prefs.getString("widget_opacity", null)?.toIntOrNull()?.coerceIn(20, 100) ?: 85
            views.setInt(R.id.widget_bg, "setImageAlpha", opacityPct * 255 / 100)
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

            var nameHidden = false
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            val widgetWidthDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
                .takeIf { it > 0 } ?: 250
            val widgetHeightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
                .takeIf { it > 0 } ?: 60
            val density = context.resources.displayMetrics.density
            fun px(dp: Float) = (dp * density).toInt()

            if (compact) {
                val oneCell = widgetWidthDp < COMPACT_ONE_CELL_MAX_DP
                val showName = widgetWidthDp >= COMPACT_TWO_CELL_MAX_DP
                val showCheckpoint = !oneCell
                nameHidden = !showName

                // 1 cell: every dp counts, use almost the whole width
                if (oneCell) {
                    views.setViewPadding(R.id.widget_content, px(2f), px(2f), px(2f), px(2f))
                } else {
                    views.setViewPadding(R.id.widget_content, px(14f), px(9f), px(14f), px(9f))
                }

                views.setViewVisibility(R.id.widget_name_row, if (showName) View.VISIBLE else View.GONE)
                views.setTextColor(R.id.widget_cell_name, colCellName)
                if (oneCell) {
                    // Always two lines: faction on top (faction color), amount below (text color)
                    val label = leadLabel
                    val text = SpannableStringBuilder()
                    if (label != null) {
                        text.append(label).append('\n')
                        text.setSpan(
                            ForegroundColorSpan(if (leadStale) colMuted else leadColor),
                            0, label.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                        )
                        val start = text.length
                        text.append(leadAmount)
                        text.setSpan(
                            ForegroundColorSpan(if (leadStale) colMuted else colText),
                            start, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                        )
                    } else {
                        text.append(if (leadAmount == "-") "-\n-" else leadAmount)
                        text.setSpan(
                            ForegroundColorSpan(colMuted),
                            0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                        )
                    }
                    text.setSpan(
                        AlignmentSpan.Standard(Layout.Alignment.ALIGN_CENTER),
                        0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                    )
                    views.setTextViewText(R.id.widget_diff, text)
                } else {
                    views.setTextViewText(R.id.widget_diff, leadText)
                    views.setTextColor(R.id.widget_diff, leadColor)
                }
                views.setTextViewText(R.id.widget_checkpoints_info, compactCheckpoint)
                views.setViewVisibility(
                    R.id.widget_checkpoints_info,
                    if (showCheckpoint) View.VISIBLE else View.GONE
                )

                // The sparkline fills whatever the name and checkpoint columns leave free
                val nameColumnDp = (maxOf(if (showName) cellName?.length ?: 0 else 0, leadText.length) * 7f)
                    .coerceIn(48f, 130f)
                val checkpointColumnDp = if (showCheckpoint) COMPACT_CHECKPOINT_COLUMN_DP else 0f
                val chartWidthDp = widgetWidthDp - COMPACT_PADDING_DP - nameColumnDp -
                        checkpointColumnDp - COMPACT_CHART_MARGIN_DP
                // Full row height (minus insets and padding)
                val chartHeightDp = (widgetHeightDp - COMPACT_VERTICAL_CHROME_DP).coerceIn(16f, 120f)
                val showChart = showName && chartWidthDp >= COMPACT_CHART_MIN_WIDTH_DP

                val history = historyArray
                val spark = if (showChart && history != null) {
                    sparkline(
                        history,
                        px(chartWidthDp),
                        px(chartHeightDp),
                        0.6f * density,
                        colEnl,
                        colRes,
                        // Dots only if there is room between the 35 points
                        dotRadiusPx = if (chartWidthDp / (CHECKPOINT_COUNT - 1) >= 3.5f) 0.7f * density else 0f,
                        lastDotRadiusPx = 1.2f * density,
                        ringColor = colWidgetBg
                    )
                } else null
                if (spark != null) {
                    views.setImageViewBitmap(R.id.widget_chart_image, spark)
                    views.setViewVisibility(R.id.widget_chart_image, View.VISIBLE)
                } else {
                    // 3+ cells: INVISIBLE (not GONE) keeps the middle area so the checkpoint
                    // stays on the right. 1-2 cells have no chart at all.
                    views.setViewVisibility(
                        R.id.widget_chart_image,
                        if (showName) View.INVISIBLE else View.GONE
                    )
                }
            } else {
                // Medium: sparkline with a flexible height (the ImageView takes what is left)
                val chartWidthDp = (widgetWidthDp - MEDIUM_PADDING_DP).coerceAtLeast(60f)
                val chartHeightDp = (widgetHeightDp - MEDIUM_CHROME_DP).coerceIn(30f, 240f)
                val history = historyArray
                val spark = if (history != null) {
                    sparkline(
                        history,
                        px(chartWidthDp),
                        px(chartHeightDp),
                        0.7f * density,
                        colEnl,
                        colRes,
                        gridColor = (colMuted and 0x00FFFFFF) or 0x55000000,
                        dotRadiusPx = 1f * density,
                        lastDotRadiusPx = 1.5f * density,
                        ringColor = colWidgetBg
                    )
                } else null
                if (spark != null) {
                    views.setImageViewBitmap(R.id.widget_chart_image, spark)
                    views.setViewVisibility(R.id.widget_chart_image, View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.widget_chart_image, View.INVISIBLE)
                }

                // Share bar (above the chart): ENL share of the combined score
                val total = enlValue.toLong() + resValue.toLong()
                if (enlValue >= 0 && resValue >= 0 && total > 0) {
                    val enlPct = Math.round(enlValue * 100.0 / total).toInt()
                    views.setTextViewText(R.id.widget_enl_pct, "ENL $enlPct %")
                    views.setTextViewText(R.id.widget_res_pct, "RES ${100 - enlPct} %")
                    views.setProgressBar(R.id.widget_share_bar, 1000, (enlValue * 1000L / total).toInt(), false)
                } else {
                    views.setTextViewText(R.id.widget_enl_pct, "-")
                    views.setTextViewText(R.id.widget_res_pct, "-")
                    views.setProgressBar(R.id.widget_share_bar, 1000, 500, false)
                }
                // Low widget: drop the percent labels so the bottom row stays visible
                views.setViewVisibility(
                    R.id.widget_pct_row,
                    if (widgetHeightDp < MEDIUM_NO_PERCENT_LABELS_BELOW_DP) View.GONE else View.VISIBLE
                )

                // Change since the previous checkpoint, in brackets below each score
                val deltas = lastDeltas(historyArray)
                views.setTextViewText(R.id.widget_enl_delta, deltas?.let { formatDelta(it.first) } ?: "")
                views.setTextViewText(R.id.widget_res_delta, deltas?.let { formatDelta(it.second) } ?: "")

                views.setTextViewText(R.id.widget_checkpoint_count, "$labelCheckpoint ${recordedCount ?: "-"}/$CHECKPOINT_COUNT")
                views.setTextViewText(R.id.widget_next_checkpoint, "$labelNextCp $nextCpTime")
                views.setTextViewText(R.id.widget_cycle_end, "$labelCycleEnd $cycleEndText")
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
            // 1-2 cells wide: the name is hidden, so the lead text opens the cell picker
            if (nameHidden) views.setOnClickPendingIntent(R.id.widget_diff, pendingIntent)

            // A tap on the chart opens the app with the cell this widget shows. The Dart side
            // reads the uri (HomeWidget.widgetClicked / initiallyLaunchedFromHomeWidget).
            val chartClickEnabled = prefs.getString("widget_chart_click", null)
                ?: flutterPrefs.getString("flutter.widget_chart_click", null)
                ?: "1"
            if (chartClickEnabled != "0") {
                val openCell = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("cellscore://opencell?cell=" + Uri.encode(specificCellId ?: globalCellId))
                )
                views.setOnClickPendingIntent(R.id.widget_chart_image, openCell)
            } else {
                views.setOnClickPendingIntent(R.id.widget_chart_image, null)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
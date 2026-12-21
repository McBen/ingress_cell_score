package net.mcben.cellscore

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import kotlin.math.min
import kotlin.random.Random

/**
 * Keeps the widgets' scores fresh while the app is not running.
 *
 * - One (inexact, non-waking) alarm per checkpoint boundary. Because it does not
 *   wake the device it is delivered when the device wakes up, i.e. when someone
 *   can actually look at the widget.
 * - On every tick: if the data already includes the current checkpoint
 *   (`last_refresh_ok_checkpoint`, written by Dart), only redraw and wait for
 *   the next boundary. Otherwise the refresh is due:
 *     - screen off or locked -> do nothing, look again in a minute
 *     - screen on and unlocked -> ask the Dart background callback to fetch,
 *       and look again after a back-off (5, 10, 20, 40, 60 min) in case it failed.
 */
object WidgetRefresh {
    private const val TAG = "WidgetRefresh"
    const val ACTION_TICK = "net.mcben.cellscore.action.REFRESH_TICK"
    const val ACTION_FINAL_TICK = "net.mcben.cellscore.action.FINAL_TICK"

    private const val PREFS = "HomeWidgetPreferences"
    private const val KEY_REFRESHED = "last_refresh_ok_checkpoint" // String, written by Dart
    private const val KEY_RETRY = "refresh_retry_count"
    private const val KEY_NEXT_TICK = "refresh_next_tick"
    private const val KEY_NEXT_TICK_BOOT = "refresh_next_tick_boot"

    private const val CHECKPOINT_MS = 5L * 3600L * 1000L
    private const val CYCLE_MS = 35L * CHECKPOINT_MS

    // Option "Cycle-Abschluss sichern" (all keys written by Dart as Strings, except the plan)
    private const val KEY_FINAL_ENABLED = "capture_cycle_end" // "1" = on
    private const val KEY_FINAL_DONE = "final_fetch_done_cycle" // cycle id, written by Dart
    private const val KEY_FINAL_AT = "final_fetch_at" // planned time (Long)
    private const val KEY_FINAL_CYCLE = "final_fetch_cycle" // cycle the plan is for (Long)
    private const val FINAL_RETRY_MS = 10L * 60_000L
    private const val GRACE_MS = 15_000L // let the server publish the new checkpoint
    // Random extra delay so that not all users ask the server at the same second
    private const val JITTER_MS = 180_000L
    private const val RETRY_JITTER_MS = 30_000L
    private const val RECHECK_MS = 60_000L // screen off / locked
    /** Written by Dart while the app is in the foreground (heartbeat, String millis). */
    private const val KEY_APP_VISIBLE_UNTIL = "app_visible_until"
    private const val BASE_RETRY_MS = 5L * 60_000L
    private const val MAX_RETRY_MS = 60L * 60_000L
    private const val MAX_BACKOFF_STEPS = 4

    private val PROVIDERS = listOf(CellScoreWidgetProvider::class.java)

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun bootCount(context: Context): Int =
        Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0)

    private fun lastRefreshedCheckpoint(context: Context): Long =
        prefs(context).getString(KEY_REFRESHED, null)?.toLongOrNull() ?: -1L

    private fun isDue(context: Context, nowMs: Long): Boolean =
        lastRefreshedCheckpoint(context) < nowMs / CHECKPOINT_MS

    private fun hasWidgets(context: Context): Boolean {
        val manager = AppWidgetManager.getInstance(context)
        return PROVIDERS.any {
            manager.getAppWidgetIds(ComponentName(context, it)).isNotEmpty()
        }
    }

    /** True while the user can actually see widgets: screen on and not locked. */
    private fun isUserPresent(context: Context): Boolean {
        val power = context.getSystemService(PowerManager::class.java)
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        return power.isInteractive && !keyguard.isKeyguardLocked
    }

    private fun tickIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetRefreshReceiver::class.java).setAction(ACTION_TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    /** Sets (replaces) the single pending tick. */
    private fun scheduleAt(context: Context, atMs: Long) {
        context.getSystemService(AlarmManager::class.java)
            .set(AlarmManager.RTC, atMs, tickIntent(context))
        prefs(context).edit()
            .putLong(KEY_NEXT_TICK, atMs)
            .putInt(KEY_NEXT_TICK_BOOT, bootCount(context))
            .apply()
    }

    /** Alarms are lost on reboot, hence the boot counter. */
    private fun isTickPending(context: Context, nowMs: Long): Boolean {
        val p = prefs(context)
        return p.getLong(KEY_NEXT_TICK, 0L) > nowMs &&
                p.getInt(KEY_NEXT_TICK_BOOT, -1) == bootCount(context)
    }

    fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(tickIntent(context))
        prefs(context).edit().remove(KEY_NEXT_TICK).remove(KEY_NEXT_TICK_BOOT).apply()
    }

    /**
     * Idempotent. Call from the providers' onUpdate / onDisabled: makes sure a tick
     * is pending while widgets exist, and removes it when the last widget is gone.
     */
    fun ensureScheduled(context: Context) {
        ensureFinalScheduled(context) // independent of the widgets
        if (!hasWidgets(context)) {
            cancel(context)
            return
        }
        val now = System.currentTimeMillis()
        if (isTickPending(context, now)) return
        // Due (e.g. widget just placed, or after a reboot): tick almost immediately.
        scheduleAt(context, if (isDue(context, now)) now + 5_000L else nextBoundary(now))
    }

    private fun nextBoundary(nowMs: Long) = (nowMs / CHECKPOINT_MS + 1) * CHECKPOINT_MS + GRACE_MS + Random.nextLong(JITTER_MS)

    fun onTick(context: Context) {
        val now = System.currentTimeMillis()
        if (!hasWidgets(context)) {
            cancel(context)
            return
        }
        val p = prefs(context)

        if (!isDue(context, now)) {
            // Data is current: schedule the next boundary, then redraw (the
            // countdown and the next checkpoint move on).
            p.edit().putInt(KEY_RETRY, 0).apply()
            scheduleAt(context, nextBoundary(now))
            redrawWidgets(context)
            return
        }

        if (!isUserPresent(context)) {
            // Nobody is looking: no request. Check again shortly. The alarm is
            // non-waking, so this only runs while the device is awake.
            scheduleAt(context, now + RECHECK_MS)
            return
        }

        // The app is open and fetches by itself (its own scheduler): do not
        // send a second request from the background isolate.
        val appVisibleUntil = p.getString(KEY_APP_VISIBLE_UNTIL, null)?.toLongOrNull() ?: 0L
        if (appVisibleUntil > now) {
            scheduleAt(context, now + RECHECK_MS)
            return
        }

        val retry = p.getInt(KEY_RETRY, 0)
        val delay = min(BASE_RETRY_MS shl min(retry, MAX_BACKOFF_STEPS), MAX_RETRY_MS) +
                Random.nextLong(RETRY_JITTER_MS)
        p.edit().putInt(KEY_RETRY, retry + 1).apply()
        // Look again after the back-off: if the fetch worked, the checkpoint is
        // marked as refreshed by then and the next tick just moves to the boundary.
        scheduleAt(context, now + delay)

        try {
            Log.d(TAG, "Refresh due, asking Dart to fetch (attempt ${retry + 1})")
            HomeWidgetBackgroundIntent
                .getBroadcast(context, Uri.parse("cellscore://refresh"))
                .send()
        } catch (e: PendingIntent.CanceledException) {
            Log.e(TAG, "Could not start the background refresh", e)
        }
    }

    // ---- Option "Cycle-Abschluss sichern" ----------------------------------------------
    // One extra request at a random time in the last 5 hours of each cycle, independent of
    // the checkpoint ticks, whether widgets exist, and whether the screen is on. The time
    // is chosen once per cycle and kept (also across reboots).

    private fun finalIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            1,
            Intent(context, WidgetRefreshReceiver::class.java).setAction(ACTION_FINAL_TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    /** Waking, but inexact (no special permission): may be delayed a few minutes in Doze. */
    private fun scheduleFinalAt(context: Context, atMs: Long) {
        context.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, finalIntent(context))
        prefs(context).edit().putLong(KEY_FINAL_AT, atMs).apply()
    }

    /** Idempotent: plans (or cancels) the extra request. */
    fun ensureFinalScheduled(context: Context) {
        val p = prefs(context)
        if (p.getString(KEY_FINAL_ENABLED, "0") != "1") {
            context.getSystemService(AlarmManager::class.java).cancel(finalIntent(context))
            p.edit().remove(KEY_FINAL_AT).remove(KEY_FINAL_CYCLE).apply()
            return
        }
        val now = System.currentTimeMillis()
        val done = p.getString(KEY_FINAL_DONE, null)?.toLongOrNull() ?: -1L
        var cycle = now / CYCLE_MS
        if (done >= cycle) cycle += 1 // this cycle is finished, plan the next one

        val planned = p.getLong(KEY_FINAL_AT, 0L)
        if (p.getLong(KEY_FINAL_CYCLE, -1L) == cycle && planned > 0L) {
            scheduleFinalAt(context, maxOf(planned, now + 5_000L)) // keep the plan
            return
        }

        val windowEnd = (cycle + 1) * CYCLE_MS
        val windowStart = windowEnd - CHECKPOINT_MS
        val lo = maxOf(windowStart + GRACE_MS, now + 5_000L)
        val hi = windowEnd - 60_000L
        val at = if (hi > lo) lo + Random.nextLong(hi - lo) else lo
        p.edit().putLong(KEY_FINAL_CYCLE, cycle).apply()
        scheduleFinalAt(context, at)
        Log.d(TAG, "Cycle-end fetch planned for cycle $cycle at $at")
    }

    fun onFinalTick(context: Context) {
        val p = prefs(context)
        val now = System.currentTimeMillis()
        val cycle = p.getLong(KEY_FINAL_CYCLE, -1L)
        val done = p.getString(KEY_FINAL_DONE, null)?.toLongOrNull() ?: -1L
        val windowEnd = (cycle + 1) * CYCLE_MS
        val enabled = p.getString(KEY_FINAL_ENABLED, "0") == "1"

        if (!enabled || cycle < 0 || done >= cycle || now >= windowEnd ||
            now < windowEnd - CHECKPOINT_MS
        ) {
            ensureFinalScheduled(context) // nothing to do (any more): plan the next one
            return
        }

        // The app is open and handles its own requests: look again a bit later
        val appVisibleUntil = p.getString(KEY_APP_VISIBLE_UNTIL, null)?.toLongOrNull() ?: 0L
        if (appVisibleUntil > now) {
            scheduleFinalAt(context, minOf(now + 5 * RECHECK_MS, windowEnd - 30_000L).coerceAtLeast(now + 5_000L))
            return
        }

        // Try again later in case this fails; Dart marks the cycle as done on success
        val retryAt = now + FINAL_RETRY_MS + Random.nextLong(RETRY_JITTER_MS)
        scheduleFinalAt(context, minOf(retryAt, windowEnd - 30_000L).coerceAtLeast(now + 5_000L))

        try {
            Log.d(TAG, "Cycle-end fetch: asking Dart to fetch")
            HomeWidgetBackgroundIntent
                .getBroadcast(context, Uri.parse("cellscore://finalfetch"))
                .send()
        } catch (e: PendingIntent.CanceledException) {
            Log.e(TAG, "Could not start the cycle-end fetch", e)
        }
    }

    /** Re-render every widget through the providers' normal onUpdate path. */
    private fun redrawWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (provider in PROVIDERS) {
            val ids = manager.getAppWidgetIds(ComponentName(context, provider))
            if (ids.isEmpty()) continue
            context.sendBroadcast(
                Intent(context, provider)
                    .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            )
        }
    }
}

class WidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            WidgetRefresh.ACTION_TICK -> WidgetRefresh.onTick(context)
            WidgetRefresh.ACTION_FINAL_TICK -> WidgetRefresh.onFinalTick(context)
            // Reboot / app update (alarms are gone), or the app changed the option
            // (Dart sends an "update" broadcast to this receiver, see WidgetSyncService)
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            AppWidgetManager.ACTION_APPWIDGET_UPDATE -> {
                WidgetRefresh.ensureFinalScheduled(context)
                WidgetRefresh.ensureScheduled(context)
            }
        }
    }
}
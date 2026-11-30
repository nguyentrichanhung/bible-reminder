package vn.biblereminder.bible_reminder

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.os.Build
import android.os.Process
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class UsageAccessBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "openUsageAccessSettings") {
            try {
                context.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(null)
            } catch (_: RuntimeException) {
                result.error("settings_unavailable", "Cannot open usage access settings", null)
            }
            return
        }
        if (call.method != "readSelectedAppDay") { result.notImplemented(); return }
        val selected = call.argument<String>("package")
        val start = call.argument<Number>("startUtcMs")?.toLong()
        val end = call.argument<Number>("endUtcMs")?.toLong()
        if (selected.isNullOrBlank() || start == null || end == null || start >= end) {
            result.error("invalid_arguments", "Invalid package or window", null); return
        }
        val date = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(start))
        fun reply(status: String, seconds: Long? = null) {
            val value = mutableMapOf<String, Any>("date" to date, "status" to status)
            if (seconds != null) value["seconds"] = seconds
            result.success(value)
        }
        val ops = context.getSystemService(AppOpsManager::class.java)
        @Suppress("DEPRECATION")
        val mode = if (Build.VERSION.SDK_INT >= 29) ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            else ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        if (mode != AppOpsManager.MODE_ALLOWED) { reply("permissionMissing"); return }
        try {
            val now = System.currentTimeMillis()
            if (start >= now) { reply("pending"); return }
            val manager = context.getSystemService(UsageStatsManager::class.java)
            val effectiveEnd = minOf(end, now)
            val history = manager.queryEvents(maxOf(0, start - 86400000L), now + 1)
            val event = UsageEvents.Event()
            val events = mutableListOf<UsageEvent>()
            while (history.hasNextEvent()) {
                history.getNextEvent(event)
                if (event.packageName != selected) continue
                @Suppress("DEPRECATION")
                when (event.eventType) {
                    UsageEvents.Event.ACTIVITY_RESUMED -> events.add(UsageEvent(event.timeStamp, selected, event.className ?: "", true))
                    UsageEvents.Event.ACTIVITY_PAUSED -> events.add(UsageEvent(event.timeStamp, selected, event.className ?: "", false))
                }
            }
            val stats = manager.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, effectiveEnd)
                ?.filter { it.packageName == selected }
            val statsMillis = if (stats.isNullOrEmpty()) null else stats.sumOf { it.totalTimeInForeground }
            val usage = computeUsageDay(events, selected, start, effectiveEnd, statsMillis)
            reply(usage.status, usage.seconds)
        } catch (_: SecurityException) {
            reply("unavailable")
        } catch (_: RuntimeException) {
            reply("unavailable")
        }
    }
}

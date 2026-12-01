package vn.biblereminder.bible_reminder

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.provider.Settings
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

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
        if (call.method == "listLaunchableApps") {
            offMain(result, "Cannot list installed apps") { launchableApps() }
            return
        }
        if (call.method != "readSelectedAppDay") { result.notImplemented(); return }
        val selected = call.argument<String>("package")
        val date = call.argument<String>("date")
        val start = call.argument<Number>("startUtcMs")?.toLong()
        val end = call.argument<Number>("endUtcMs")?.toLong()
        val countFrom = call.argument<Number>("countFromMs")?.toLong()
        if (selected.isNullOrBlank() || date == null || !date.matches(Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")) || start == null || end == null || start >= end) {
            result.error("invalid_arguments", "Invalid package, reporting date or window", null); return
        }
        if (context.packageManager.getLaunchIntentForPackage(selected) == null) {
            result.success(mapOf("date" to date, "status" to "readerMissing")); return
        }
        offMain(result, "Usage query failed") {
            val usage = readSelectedAppSeconds(context, selected, start, end, countFrom)
            val value = mutableMapOf<String, Any>("date" to date, "status" to usage.status)
            usage.seconds?.let { value["seconds"] = it }
            value
        }
    }

    /**
     * Platform channel handlers run on the UI thread. Rendering every launcher icon and
     * querying usage events take up to seconds on a slow device, so do the work on one
     * background thread and reply on the main thread, as the channel requires.
     */
    private fun offMain(result: MethodChannel.Result, failure: String, work: () -> Any?) {
        worker.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (_: RuntimeException) {
                main.post { result.error("unavailable", failure, null) }
            }
        }
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private fun launchableApps(): List<Map<String, Any?>> {
        val manager = context.packageManager
        return manager.queryIntentActivities(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),
            0,
        ).map { it.activityInfo }
            .filter { it.packageName != context.packageName }
            .distinctBy { it.packageName }
            .map { info ->
                mapOf(
                    "package" to info.packageName,
                    "label" to info.loadLabel(manager).toString(),
                    "icon" to iconPng(info.loadIcon(manager)),
                )
            }
            .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it["label"] as String })
    }

    private fun iconPng(drawable: Drawable?): ByteArray? {
        if (drawable == null) return null
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, 96, 96)
        drawable.draw(Canvas(bitmap))
        val out = ByteArrayOutputStream()
        return if (bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) out.toByteArray() else null
    }
}

/** Today's usage for [pkg] from [countFrom]; any non-measured result carries its status with null seconds. */
fun readSelectedAppSeconds(context: Context, pkg: String, start: Long, end: Long, countFrom: Long? = null): UsageResult {
    val ops = context.getSystemService(AppOpsManager::class.java)
    @Suppress("DEPRECATION")
    val mode = if (Build.VERSION.SDK_INT >= 29) ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        else ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
    if (mode != AppOpsManager.MODE_ALLOWED) return UsageResult("permissionMissing")
    try {
        val now = System.currentTimeMillis()
        if (start >= now) return UsageResult("pending")
        val manager = context.getSystemService(UsageStatsManager::class.java)
        val effectiveEnd = minOf(end, now)
        val history = manager.queryEvents(maxOf(0, start - 86400000L), now + 1)
        val event = UsageEvents.Event()
        val events = mutableListOf<UsageEvent>()
        while (history.hasNextEvent()) {
            history.getNextEvent(event)
            if (event.packageName != pkg) continue
            @Suppress("DEPRECATION")
            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> events.add(UsageEvent(event.timeStamp, pkg, event.className ?: "", true))
                UsageEvents.Event.ACTIVITY_PAUSED -> events.add(UsageEvent(event.timeStamp, pkg, event.className ?: "", false))
            }
        }
        val stats = manager.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, effectiveEnd)
            ?.filter { it.packageName == pkg }
        val statsMillis = if (stats.isNullOrEmpty()) null else stats.sumOf { it.totalTimeInForeground }
        return computeUsageDay(events, pkg, start, effectiveEnd, statsMillis, countFrom)
    } catch (_: SecurityException) {
        return UsageResult("unavailable")
    } catch (_: RuntimeException) {
        return UsageResult("unavailable")
    }
}

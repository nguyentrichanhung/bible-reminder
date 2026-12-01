package vn.biblereminder.bible_reminder

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import kotlin.math.ceil

object ReminderLogic {
    const val WINDOW_MILLIS = 10 * 60_000L

    /**
     * The next instant the reminder is due: the local [hour]:[minute] on the
     * first date that is not [lastFiredDate]. An occurrence whose 10-minute
     * window still contains [nowMillis] is due now, even when a later offset of
     * the same autumn overlap is already ahead of it; otherwise the next future
     * occurrence wins. Only one occurrence fires per local date.
     */
    fun nextTrigger(
        nowMillis: Long,
        hour: Int,
        minute: Int,
        zone: ZoneId,
        lastFiredDate: String?,
    ): Long {
        val now = Instant.ofEpochMilli(nowMillis)
        var date = now.atZone(zone).toLocalDate()
        while (true) {
            if (date.toString() != lastFiredDate) {
                val local = date.atTime(hour, minute)
                val offsets = zone.rules.getValidOffsets(local)
                val candidates = if (offsets.isEmpty()) {
                    listOf(local.atZone(zone).toInstant()) // spring gap: shift past the missing hour
                } else {
                    offsets.map { local.toInstant(it) }
                }
                // An open window wins over a later candidate of the same date.
                if (candidates.any { !it.isBefore(now.minusMillis(WINDOW_MILLIS)) && !it.isAfter(now) }) return nowMillis
                candidates.filter { it.isAfter(now) }.minOrNull()?.let { return it.toEpochMilli() }
            }
            date = date.plusDays(1)
        }
    }

    /** Convenience for callers with no delivery history. */
    fun nextTrigger(nowMillis: Long, hour: Int, minute: Int, zone: ZoneId): Long =
        nextTrigger(nowMillis, hour, minute, zone, null)

    fun shouldNotify(seconds: Long?, goalMinutes: Int): Boolean =
        seconds == null || seconds < goalMinutes * 60L

    /** R31: each local date notifies once, so a date already claimed is done. */
    fun shouldFireOn(lastFiredDate: String?, today: String): Boolean =
        lastFiredDate != today

    /**
     * Today's credit for the notification: the merged stored value and a fresh
     * query, whichever is larger. Null means neither measured anything.
     */
    fun effectiveSeconds(storedSeconds: Long?, liveSeconds: Long?): Long? = when {
        storedSeconds == null -> liveSeconds
        liveSeconds == null -> storedSeconds
        else -> maxOf(storedSeconds, liveSeconds)
    }

    fun body(seconds: Long?, goalMinutes: Int): String? {
        if (seconds == null) return null
        val minutes = ceil((goalMinutes * 60L - seconds) / 60.0).toLong()
        return "$minutes min to reach today's goal"
    }
}

object ReminderScheduler {
    private const val PREFS = "reminder"

    fun preferences(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /**
     * Sets the alarm for the given settings and only then commits them, so a call
     * that fails leaves the previous configuration — and the screen that reported
     * the failure — in place.
     */
    fun schedule(context: Context, hour: Int, minute: Int, packageName: String?, goalMinutes: Int, offsetSeconds: Int, readerSince: Long?) {
        val trigger = ReminderLogic.nextTrigger(
            System.currentTimeMillis(),
            hour,
            minute,
            ZoneId.systemDefault(),
            preferences(context).getString("lastFiredDate", null),
        )
        context.getSystemService(AlarmManager::class.java)
            .setWindow(AlarmManager.RTC_WAKEUP, trigger, ReminderLogic.WINDOW_MILLIS, alarm(context))
        val editor = preferences(context).edit()
            .putBoolean("enabled", true)
            .putInt("hour", hour)
            .putInt("minute", minute)
            .putString("package", packageName)
            .putInt("goalMinutes", goalMinutes)
            .putInt("offsetSeconds", offsetSeconds)
        // R35: the live query counts from the same instant as the app's catch-up.
        if (readerSince == null) editor.remove("readerSince") else editor.putLong("readerSince", readerSince)
        editor.apply()
    }

    /** Inexact on purpose: a 10-minute window needs no SCHEDULE_EXACT_ALARM permission. */
    fun schedule(context: Context) {
        val prefs = preferences(context)
        if (!prefs.getBoolean("enabled", false)) return
        val trigger = ReminderLogic.nextTrigger(
            System.currentTimeMillis(),
            prefs.getInt("hour", 0),
            prefs.getInt("minute", 0),
            ZoneId.systemDefault(),
            prefs.getString("lastFiredDate", null),
        )
        context.getSystemService(AlarmManager::class.java)
            .setWindow(AlarmManager.RTC_WAKEUP, trigger, ReminderLogic.WINDOW_MILLIS, alarm(context))
    }

    /** R30: today's stored credit, sent after every refresh that stored a day. */
    fun saveToday(context: Context, dateKey: String, seconds: Long?) {
        val editor = preferences(context).edit().putString("todayDateKey", dateKey)
        if (seconds == null) editor.remove("todaySeconds") else editor.putLong("todaySeconds", seconds)
        editor.apply()
    }

    fun cancel(context: Context) {
        preferences(context).edit().putBoolean("enabled", false).apply()
        context.getSystemService(AlarmManager::class.java).cancel(alarm(context))
    }

    private fun alarm(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, ReminderReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

class ReminderBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val waitingForPermission = mutableListOf<MethodChannel.Result>()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> {
                val hour = call.argument<Int>("hour")
                val minute = call.argument<Int>("minute")
                val goalMinutes = call.argument<Int>("goalMinutes")
                if (hour == null || minute == null || goalMinutes == null) {
                    result.error("invalid_arguments", "hour, minute and goalMinutes are required", null)
                    return
                }
                ReminderScheduler.schedule(
                    activity,
                    hour,
                    minute,
                    call.argument<String>("package"),
                    goalMinutes,
                    call.argument<Int>("offsetSeconds") ?: 0,
                    call.argument<Number>("readerSince")?.toLong(),
                )
                result.success(null)
            }
            "cancel" -> {
                ReminderScheduler.cancel(activity)
                result.success(null)
            }
            "updateToday" -> {
                val dateKey = call.argument<String>("dateKey")
                if (dateKey == null) {
                    result.error("invalid_arguments", "dateKey is required", null)
                    return
                }
                ReminderScheduler.saveToday(activity, dateKey, call.argument<Int>("seconds")?.toLong())
                result.success(null)
            }
            "requestPermission" -> requestPermission(result)
            else -> result.notImplemented()
        }
    }

    private fun requestPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        waitingForPermission.add(result)
        if (waitingForPermission.size == 1) {
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        val results = waitingForPermission.toList()
        waitingForPermission.clear()
        results.forEach { it.success(granted) }
    }

    /** A destroyed activity never delivers the permission result, so answer false. */
    fun onActivityDestroyed() {
        val results = waitingForPermission.toList()
        waitingForPermission.clear()
        results.forEach { it.success(false) }
    }

    private companion object {
        const val PERMISSION_REQUEST = 7042
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val appContext = context.applicationContext
        try {
            // The usage query must stay off the main thread, so goAsync keeps the process alive.
            Thread {
                try {
                    try {
                        notifyIfBehind(appContext)
                    } finally {
                        // Tomorrow's alarm is planned even when today's check fails.
                        ReminderScheduler.schedule(appContext)
                    }
                } catch (_: RuntimeException) {
                    // A failed reminder must never crash the app.
                } finally {
                    pending.finish()
                }
            }.start()
        } catch (_: Throwable) {
            try {
                ReminderScheduler.schedule(appContext)
            } catch (_: RuntimeException) {
                // Nothing left to do; the boot receiver retries.
            }
            pending.finish()
        }
    }

    private fun notifyIfBehind(context: Context) {
        val prefs = ReminderScheduler.preferences(context)
        if (!prefs.getBoolean("enabled", false)) return
        // R31: record the delivery first, so reopening the app (or a second alarm
        // in an autumn overlap) never fires the same local day twice.
        val today = LocalDate.now(ZoneId.systemDefault()).toString()
        // Check and claim together, so two overlapping deliveries cannot both pass.
        val claimed = synchronized(ReminderReceiver::class.java) {
            if (!ReminderLogic.shouldFireOn(prefs.getString("lastFiredDate", null), today)) {
                false
            } else {
                prefs.edit().putString("lastFiredDate", today).commit()
                true
            }
        }
        if (!claimed) return
        val packageName = prefs.getString("package", null)
        val goalMinutes = prefs.getInt("goalMinutes", 0)
        val offsetSeconds = prefs.getInt("offsetSeconds", 0)
        val readerSince = if (prefs.contains("readerSince")) prefs.getLong("readerSince", 0L) else null
        val seconds = ReminderLogic.effectiveSeconds(
            storedSeconds = storedToday(prefs, offsetSeconds),
            liveSeconds = if (packageName == null) null else todaySeconds(context, packageName, offsetSeconds, readerSince),
        )
        if (!ReminderLogic.shouldNotify(seconds, goalMinutes)) return
        post(context, packageName, ReminderLogic.body(seconds, goalMinutes))
    }

    /** The stored credit only counts when it belongs to the current reporting day. */
    private fun storedToday(prefs: SharedPreferences, offsetSeconds: Int): Long? {
        if (prefs.getString("todayDateKey", null) != reportingDateKey(offsetSeconds)) return null
        if (!prefs.contains("todaySeconds")) return null
        return prefs.getLong("todaySeconds", 0)
    }

    private fun reportingDateKey(offsetSeconds: Int): String =
        Instant.ofEpochMilli(System.currentTimeMillis() + offsetSeconds * 1000L)
            .atZone(ZoneOffset.UTC)
            .toLocalDate()
            .toString()

    private fun todaySeconds(context: Context, packageName: String, offsetSeconds: Int, countFrom: Long?): Long? {
        val offsetMillis = offsetSeconds * 1000L
        val localNow = System.currentTimeMillis() + offsetMillis
        val start = localNow - Math.floorMod(localNow, 86_400_000L) - offsetMillis
        val usage = readSelectedAppSeconds(context, packageName, start, start + 86_400_000L, countFrom)
        return if (usage.status == "measured") usage.seconds else null
    }

    private fun post(context: Context, packageName: String?, body: String?) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel("daily_reminder", "Daily reminder", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        manager.notify(
            1,
            NotificationCompat.Builder(context, "daily_reminder")
                .setSmallIcon(R.drawable.ic_stat_reminder)
                .setContentTitle("Time to read")
                .setContentText(body)
                .setAutoCancel(true)
                .setContentIntent(open(context, packageName))
                .build(),
        )
    }

    private fun open(context: Context, packageName: String?): PendingIntent {
        val launch = packageName?.let { context.packageManager.getLaunchIntentForPackage(it) }
        val intent = (launch ?: Intent(context, MainActivity::class.java)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

class RescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        ReminderScheduler.schedule(context)
    }
}

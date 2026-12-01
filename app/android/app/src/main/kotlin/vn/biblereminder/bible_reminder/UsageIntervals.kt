package vn.biblereminder.bible_reminder

import kotlin.math.abs

data class UsageEvent(val time: Long, val packageName: String, val activity: String, val resumed: Boolean)
data class UsageResult(val status: String, val seconds: Long? = null)

fun computeUsageDay(events: List<UsageEvent>, selected: String, start: Long, end: Long, statsMillis: Long?): UsageResult {
    val active = mutableMapOf<String, Long>()
    val lastEdge = mutableMapOf<String, Boolean>()
    val intervals = mutableListOf<Pair<Long, Long>>()
    fun addInterval(from: Long, until: Long) {
        val left = maxOf(from, start)
        val right = minOf(until, end)
        if (left < right) intervals.add(left to right)
    }
    for (event in events.sortedBy { it.time }) {
        if (event.packageName != selected || lastEdge[event.activity] == event.resumed) continue
        lastEdge[event.activity] = event.resumed
        if (event.resumed) {
            active[event.activity] = event.time
        } else {
            val from = active.remove(event.activity)
            if (from != null) addInterval(from, event.time)
            else if (event.time >= start) addInterval(start, event.time)
        }
    }
    for (from in active.values) addInterval(from, end)
    var total = 0L
    var coveredUntil = start
    for ((left, right) in intervals.sortedBy { it.first }) {
        if (right > coveredUntil) total += right - maxOf(left, coveredUntil)
        coveredUntil = maxOf(coveredUntil, right)
    }
    total = total.coerceAtMost(end - start)
    // A large disagreement in either direction makes the event estimate unreliable.
    if (statsMillis == null || statsMillis < 0 || abs(statsMillis - total) > 60000 || (total == 0L && statsMillis > 0)) {
        return UsageResult("pending")
    }
    return UsageResult("measured", total / 1000)
}

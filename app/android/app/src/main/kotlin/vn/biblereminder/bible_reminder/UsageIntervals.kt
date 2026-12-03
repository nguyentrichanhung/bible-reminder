package vn.biblereminder.bible_reminder

import kotlin.math.abs

data class UsageEvent(val time: Long, val packageName: String, val activity: String, val resumed: Boolean)
data class UsageResult(val status: String, val seconds: Long? = null)

/**
 * The measured seconds for [selected] on the day [start]..[end]. The event total is
 * corroborated against the whole day, because the daily aggregate covers the whole
 * bucket; [countFrom] only clips what is credited, so the day a reader was switched
 * on can keep the full-day corroboration and still count from the switch.
 */
fun computeUsageDay(events: List<UsageEvent>, selected: String, start: Long, end: Long, statsMillis: Long?, countFrom: Long? = null): UsageResult {
    val total = activeMillis(events, selected, start, end)
    // A large disagreement in either direction makes the event estimate unreliable.
    if (statsMillis == null || statsMillis < 0 || abs(statsMillis - total) > 60000 || (total == 0L && statsMillis > 0)) {
        return UsageResult("pending")
    }
    val from = if (countFrom == null) start else maxOf(start, countFrom)
    val credited = if (from <= start) total else activeMillis(events, selected, from, end)
    return UsageResult("measured", credited / 1000)
}

private fun activeMillis(events: List<UsageEvent>, selected: String, start: Long, end: Long): Long {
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
    // An empty window (a switch after the query end) credits nothing, never a negative.
    total = total.coerceAtMost(maxOf(0L, end - start))
    return total
}

package vn.biblereminder.bible_reminder

data class UsageEvent(val time: Long, val packageName: String, val activity: String, val resumed: Boolean)

fun foregroundMillis(events: List<UsageEvent>, selected: String, start: Long, end: Long): Long {
    val active = mutableMapOf<String, Long>()
    val intervals = mutableListOf<Pair<Long, Long>>()
    for (event in events.sortedBy { it.time }) {
        if (event.packageName != selected) continue
        if (event.resumed) {
            active.putIfAbsent(event.activity, event.time)
        } else {
            val from = active.remove(event.activity) ?: continue
            val left = maxOf(from, start)
            val right = minOf(event.time, end)
            if (left < right) intervals.add(left to right)
        }
    }
    var total = 0L
    var coveredUntil = start
    for ((left, right) in intervals.sortedBy { it.first }) {
        if (right > coveredUntil) total += right - maxOf(left, coveredUntil)
        coveredUntil = maxOf(coveredUntil, right)
    }
    return total
}

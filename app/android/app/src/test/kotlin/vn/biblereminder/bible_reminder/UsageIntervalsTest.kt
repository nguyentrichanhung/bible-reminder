package vn.biblereminder.bible_reminder

import org.junit.Assert.assertEquals
import org.junit.Test

class UsageIntervalsTest {
    private fun event(time: Long, pkg: String = "reader", activity: String = "A", resumed: Boolean = true) =
        UsageEvent(time, pkg, activity, resumed)

    @Test fun separatedSessions() {
        assertEquals(30L, foregroundMillis(listOf(event(10), event(20, resumed = false), event(30), event(50, resumed = false)), "reader", 0, 100))
    }
    @Test fun ignoresOtherPackages() {
        assertEquals(10L, foregroundMillis(listOf(event(10), event(20, resumed = false), event(30, "other"), event(80, "other", resumed = false)), "reader", 0, 100))
    }
    @Test fun clipsWindow() {
        assertEquals(20L, foregroundMillis(listOf(event(5), event(25, resumed = false), event(95), event(110, resumed = false)), "reader", 10, 100))
    }
    @Test fun duplicatesAndOverlapsAreNotDoubleCounted() {
        assertEquals(30L, foregroundMillis(listOf(event(10), event(10), event(15, activity = "B"), event(30, resumed = false), event(40, activity = "B", resumed = false), event(40, activity = "B", resumed = false)), "reader", 0, 100))
    }
    @Test fun missingEdgesAreNotCounted() {
        assertEquals(0L, foregroundMillis(listOf(event(10, resumed = false), event(20)), "reader", 0, 100))
    }
}

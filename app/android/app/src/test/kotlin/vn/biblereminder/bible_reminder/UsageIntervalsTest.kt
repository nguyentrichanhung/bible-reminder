package vn.biblereminder.bible_reminder

import org.junit.Assert.assertEquals
import org.junit.Test

class UsageIntervalsTest {
    private fun event(time: Long, pkg: String = "reader", activity: String = "A", resumed: Boolean = true) =
        UsageEvent(time * 1000, pkg, activity, resumed)
    private fun measure(events: List<UsageEvent>, statsSeconds: Long?, start: Long = 0, end: Long = 200, countFrom: Long? = null) =
        computeUsageDay(events, "reader", start * 1000, end * 1000, statsSeconds?.times(1000), countFrom?.times(1000))

    @Test fun separatedSessionsAndOtherPackage() {
        assertEquals(UsageResult("measured", 30), measure(listOf(event(10), event(20, resumed = false), event(30), event(50, resumed = false), event(60, "other"), event(190, "other", resumed = false)), 30))
    }
    @Test fun completeSessionSpanningEntireWindow() {
        assertEquals(UsageResult("measured", 3600), measure(listOf(event(5), event(3620, resumed = false)), 3590, 10, 3610))
    }
    @Test fun lonePauseCannotOvercountWhenStatsDisagree() {
        assertEquals(UsageResult("pending"), measure(listOf(event(3500, resumed = false)), 30, 0, 3600))
    }
    @Test fun duplicatePauseAndOverlapDoNotDoubleCount() {
        assertEquals(UsageResult("measured", 30), measure(listOf(event(10), event(10), event(15, activity = "B"), event(30, resumed = false), event(30, resumed = false), event(40, activity = "B", resumed = false)), 30))
    }
    @Test fun partiallyRetainedHistoryIsPending() {
        assertEquals(UsageResult("pending"), measure(listOf(event(10), event(20, resumed = false)), 71))
    }
    @Test fun toleranceIsInclusive() {
        assertEquals(UsageResult("measured", 10), measure(listOf(event(10), event(20, resumed = false)), 70))
    }
    @Test fun missingStatsCannotProveCoverage() {
        assertEquals(UsageResult("pending"), measure(listOf(event(10), event(20, resumed = false)), null))
        assertEquals(UsageResult("pending"), measure(emptyList(), null))
        assertEquals(UsageResult("measured", 0), measure(emptyList(), 0))
        assertEquals(UsageResult("pending"), measure(emptyList(), 1))
    }
    @Test fun unmatchedEdgesClipToWindow() {
        assertEquals(UsageResult("measured", 30), measure(listOf(event(20, resumed = false), event(90)), 30, 10, 110))
    }
    @Test fun unmatchedPauseAfterWindowIsClipped() {
        assertEquals(UsageResult("measured", 100), measure(listOf(event(120, resumed = false)), 100, 10, 110))
    }
    @Test fun unmatchedPauseBeforeWindowIsIgnored() {
        assertEquals(UsageResult("measured", 0), measure(listOf(event(5, resumed = false)), 0, 10, 110))
    }
    @Test fun unmatchedResumeClosesAtWindowEnd() {
        assertEquals(UsageResult("measured", 20), measure(listOf(event(90)), 20, 10, 110))
    }
    @Test fun fullDaySessionIsClamped() {
        assertEquals(UsageResult("measured", 100), measure(listOf(event(5), event(200, resumed = false)), 100, 10, 110))
    }
    @Test fun switchDayClipsTheMeasuredTotalButCorroboratesTheWholeDay() {
        // 20 minutes before the switch at 1200 and 5 after: the daily aggregate
        // covers all 25, so the clipped 5 minutes are trustworthy.
        val events = listOf(event(0), event(1200, resumed = false), event(1300), event(1600, resumed = false))
        assertEquals(UsageResult("measured", 300), measure(events, 1500, 0, 2000, countFrom = 1200))
        assertEquals(UsageResult("measured", 1500), measure(events, 1500, 0, 2000))
    }
    @Test fun aCutoffAfterTheWindowCreditsZeroNotANegative() {
        val events = listOf(event(0), event(1500, resumed = false))
        assertEquals(UsageResult("measured", 0), measure(events, 1500, 0, 2000, countFrom = 5000))
    }
}

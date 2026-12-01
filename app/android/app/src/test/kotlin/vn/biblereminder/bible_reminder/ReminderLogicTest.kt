package vn.biblereminder.bible_reminder

import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReminderLogicTest {
    private val berlin = ZoneId.of("Europe/Berlin")
    private fun at(day: Int, hour: Int, minute: Int, zone: ZoneId = berlin) =
        ZonedDateTime.of(LocalDateTime.of(2026, 3, day, hour, minute), zone).toInstant().toEpochMilli()

    @Test fun nextTriggerLaterToday() {
        assertEquals(at(28, 7, 0), ReminderLogic.nextTrigger(at(28, 6, 59), 7, 0, berlin))
    }

    @Test fun nextTriggerAtTheExactMinuteIsDueNow() {
        assertEquals(at(28, 7, 0), ReminderLogic.nextTrigger(at(28, 7, 0), 7, 0, berlin))
    }

    @Test fun openingInsideTheWindowKeepsTodaysReminderDue() {
        // 07:03 with no delivery today: the 07:00 window is still open.
        assertEquals(at(28, 7, 3), ReminderLogic.nextTrigger(at(28, 7, 3), 7, 0, berlin))
    }

    @Test fun afterTodaysDeliveryTheNextTriggerIsTomorrow() {
        assertEquals(at(29, 7, 0), ReminderLogic.nextTrigger(at(28, 7, 3), 7, 0, berlin, "2026-03-28"))
    }

    @Test fun aDeliveredAutumnOverlapDoesNotRepeatOnTheSameDay() {
        // 02:30 happens at 00:30Z and again at 01:30Z on 2026-10-25; once the first
        // was delivered, the day is done and the next trigger is the 26th.
        val firstHalfPastTwo = Instant.parse("2026-10-25T00:30:00Z").toEpochMilli()
        val next = ReminderLogic.nextTrigger(firstHalfPastTwo + 60_000, 2, 30, berlin, "2026-10-25")
        assertEquals(
            LocalDateTime.of(2026, 10, 26, 2, 30),
            LocalDateTime.ofInstant(Instant.ofEpochMilli(next), berlin),
        )
    }

    @Test fun nextTriggerAcrossTheSpringDstChangeKeepsLocalTime() {
        val next = ReminderLogic.nextTrigger(at(28, 20, 0), 7, 0, berlin)
        assertEquals(LocalDateTime.of(2026, 3, 29, 7, 0), LocalDateTime.ofInstant(java.time.Instant.ofEpochMilli(next), berlin))
    }

    @Test fun nextTriggerUsesTheSecondOffsetOfAnAutumnOverlap() {
        // Europe/Berlin 2026-10-25: 02:30 happens at 00:30Z (CEST) and again at 01:30Z (CET).
        // 01:00Z is past the 10-minute window of the first, so the second is next.
        val firstHalfPastTwo = Instant.parse("2026-10-25T00:30:00Z").toEpochMilli()
        val secondHalfPastTwo = Instant.parse("2026-10-25T01:30:00Z").toEpochMilli()
        assertEquals(secondHalfPastTwo, ReminderLogic.nextTrigger(firstHalfPastTwo + 30 * 60_000, 2, 30, berlin))
    }

    @Test fun anOpenFirstOffsetInTheAutumnOverlapIsDueNow() {
        // 00:31Z is inside the window of the first 02:30 (00:30Z) and the local date
        // has not been delivered, so the reminder is due now, not at 01:30Z.
        val now = Instant.parse("2026-10-25T00:31:00Z").toEpochMilli()
        assertEquals(now, ReminderLogic.nextTrigger(now, 2, 30, berlin))
    }

    @Test fun aClaimedOverlapDateMovesToTheNextDay() {
        val now = Instant.parse("2026-10-25T00:31:00Z").toEpochMilli()
        val next = ReminderLogic.nextTrigger(now, 2, 30, berlin, "2026-10-25")
        assertEquals(
            LocalDateTime.of(2026, 10, 26, 2, 30),
            LocalDateTime.ofInstant(Instant.ofEpochMilli(next), berlin),
        )
    }

    @Test fun aClaimedDateGivesNoNotification() {
        assertFalse(ReminderLogic.shouldFireOn("2026-10-25", "2026-10-25"))
        assertTrue(ReminderLogic.shouldFireOn(null, "2026-10-25"))
    }

    @Test fun shouldNotifyOnlyBelowTheGoal() {
        assertFalse(ReminderLogic.shouldNotify(1200, 20))
        assertTrue(ReminderLogic.shouldNotify(null, 20))
    }

    @Test fun storedCreditKeepsTheReminderQuietWhenTheLiveQueryIsLow() {
        // 38 stored minutes against a 20-minute goal, 2 live minutes: reached.
        assertFalse(ReminderLogic.shouldNotify(ReminderLogic.effectiveSeconds(2280, 120), 20))
    }

    @Test fun nothingMeasuredNotifiesWithoutABody() {
        val effective = ReminderLogic.effectiveSeconds(null, null)
        assertEquals(null, effective)
        assertTrue(ReminderLogic.shouldNotify(effective, 20))
        assertEquals(null, ReminderLogic.body(effective, 20))
    }

    @Test fun liveAboveStoredWins() {
        assertEquals(1200L, ReminderLogic.effectiveSeconds(600, 1200))
    }

    @Test fun theLiveQueryCountsOnlyFromTheSwitch() {
        // B was used for 25 minutes before the switch and not at all after it, so
        // with no stored credit the reminder still has the 20-minute goal to meet.
        val events = listOf(UsageEvent(0, "reader", "A", true), UsageEvent(1_500_000, "reader", "A", false))
        val live = computeUsageDay(events, "reader", 0, 86_400_000, 1_500_000, countFrom = 1_500_000)
        assertEquals(UsageResult("measured", 0), live)
        assertTrue(ReminderLogic.shouldNotify(ReminderLogic.effectiveSeconds(null, live.seconds), 20))
    }

    @Test fun bodyRoundsTheRemainingMinutesUp() {
        assertEquals("1 min to reach today's goal", ReminderLogic.body(1150, 20))
        assertEquals(null, ReminderLogic.body(null, 20))
    }
}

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

    @Test fun nextTriggerAtTheExactMinuteIsTomorrow() {
        assertEquals(at(29, 7, 0), ReminderLogic.nextTrigger(at(28, 7, 0), 7, 0, berlin))
    }

    @Test fun nextTriggerAcrossTheSpringDstChangeKeepsLocalTime() {
        val next = ReminderLogic.nextTrigger(at(28, 20, 0), 7, 0, berlin)
        assertEquals(LocalDateTime.of(2026, 3, 29, 7, 0), LocalDateTime.ofInstant(java.time.Instant.ofEpochMilli(next), berlin))
    }

    @Test fun nextTriggerUsesTheSecondOffsetOfAnAutumnOverlap() {
        // Europe/Berlin 2026-10-25: 02:30 happens at 00:30Z (CEST) and again at 01:30Z (CET).
        val firstHalfPastTwo = Instant.parse("2026-10-25T00:30:00Z").toEpochMilli()
        val secondHalfPastTwo = Instant.parse("2026-10-25T01:30:00Z").toEpochMilli()
        assertEquals(secondHalfPastTwo, ReminderLogic.nextTrigger(firstHalfPastTwo + 60_000, 2, 30, berlin))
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

    @Test fun bodyRoundsTheRemainingMinutesUp() {
        assertEquals("1 min to reach today's goal", ReminderLogic.body(1150, 20))
        assertEquals(null, ReminderLogic.body(null, 20))
    }
}

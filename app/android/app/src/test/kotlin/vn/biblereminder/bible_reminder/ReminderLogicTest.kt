package vn.biblereminder.bible_reminder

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

    @Test fun shouldNotifyOnlyBelowTheGoal() {
        assertFalse(ReminderLogic.shouldNotify(1200, 20))
        assertTrue(ReminderLogic.shouldNotify(null, 20))
    }

    @Test fun bodyRoundsTheRemainingMinutesUp() {
        assertEquals("1 min to reach today's goal", ReminderLogic.body(1150, 20))
        assertEquals(null, ReminderLogic.body(null, 20))
    }
}

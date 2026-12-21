package app.benchtalk.android.screens.family

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Times on messages and in the list, in the phone's time zone (the iOS MessageFormat). */
object MessageFormat {
    private val locale = Locale.US
    private val clock = DateTimeFormatter.ofPattern("h:mm a", locale)
    private val weekday = DateTimeFormatter.ofPattern("EEE", locale)
    private val monthDay = DateTimeFormatter.ofPattern("MMM d", locale)

    private fun daysAgo(date: Instant, now: Instant, zone: ZoneId) =
        ChronoUnit.DAYS.between(date.atZone(zone).toLocalDate(), now.atZone(zone).toLocalDate())

    /** In the list: a time today, a weekday this week, else a date. */
    fun listTime(date: Instant, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
        val local = date.atZone(zone)
        val days = daysAgo(date, now, zone)
        return when {
            days <= 0L -> local.format(clock)
            days == 1L -> "Yesterday"
            days < 7L -> local.format(weekday)
            else -> local.format(monthDay)
        }
    }

    /** Under a message: a time today, else the day and the time. */
    fun messageTime(date: Instant, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
        val local = date.atZone(zone)
        val time = local.format(clock)
        return when (daysAgo(date, now, zone)) {
            0L -> time
            1L -> "Yesterday $time"
            else -> "${local.format(monthDay)}, $time"
        }
    }

    /** When someone read a message, as the web says it: "today at 3:42 PM", "yesterday at …", a weekday this week, else "Dec 3 at …". */
    fun readTime(date: Instant, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
        val local = date.atZone(zone)
        val days = daysAgo(date, now, zone)
        val day = when {
            days <= 0L -> "today"
            days == 1L -> "yesterday"
            days < 7L -> local.format(weekday)
            else -> local.format(monthDay)
        }
        return "$day at ${local.format(clock)}"
    }
}

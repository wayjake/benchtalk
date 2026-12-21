package app.benchtalk.android.screens.family

import app.benchtalk.android.api.EventJob
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.FamilySchedule
import app.benchtalk.android.api.ScheduleEvent
import app.benchtalk.android.api.Tournament
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/**
 * The schedule's words for days and times, as the web writes them
 * (app/utils/dates.ts). The API sends calendar days ("2026-12-12") and wall
 * clock times ("09:00") at the field, never instants, so nothing here
 * converts time zones: 9:00 at the field is 9:00 on the card.
 */
object ScheduleFormat {
    private val locale = Locale.US
    private val monthDay = DateTimeFormatter.ofPattern("MMM d", locale)
    private val monthDayYear = DateTimeFormatter.ofPattern("MMM d, yyyy", locale)
    private val weekdayShortFormat = DateTimeFormatter.ofPattern("EEE", locale)
    private val weekdayFormat = DateTimeFormatter.ofPattern("EEEE", locale)
    private val shortDateFormat = DateTimeFormatter.ofPattern("EEE, MMM d", locale)
    private val longDateFormat = DateTimeFormatter.ofPattern("EEEE, MMMM d", locale)

    private fun day(iso: String?): LocalDate? = iso?.let { runCatching { LocalDate.parse(it.take(10)) }.getOrNull() }

    /** "9:00 AM" from "09:00"; null for null or anything else. */
    fun time(hhmm: String?): String? {
        val parts = hhmm?.split(':')?.mapNotNull { it.toIntOrNull() } ?: return null
        if (parts.size < 2 || parts[0] !in 0..23 || parts[1] !in 0..59) return null
        val hour = if (parts[0] % 12 == 0) 12 else parts[0] % 12
        return "$hour:${parts[1].toString().padStart(2, '0')} ${if (parts[0] < 12) "AM" else "PM"}"
    }

    /** "5:30 – 7:00 PM", or the start alone. Both AM/PM marks when they differ. */
    fun timeRange(start: String?, end: String?): String? {
        val from = time(start) ?: return null
        val to = time(end) ?: return from
        return if (from.takeLast(2) == to.takeLast(2)) "${from.dropLast(3)} – $to" else "$from – $to"
    }

    /** The card's time line: a game's start, a practice's range. */
    fun eventTime(type: EventType, start: String?, end: String?): String? =
        if (type == EventType.Practice) timeRange(start, end) else time(start)

    /** "SAT" for the date tile. */
    fun weekdayShort(iso: String): String = day(iso)?.format(weekdayShortFormat)?.uppercase(locale) ?: ""

    /** "12" for the date tile. */
    fun dayOfMonth(iso: String): String = day(iso)?.dayOfMonth?.toString() ?: ""

    /** "Saturday, December 12" */
    fun longDate(iso: String): String = day(iso)?.format(longDateFormat) ?: iso

    /** "Sat, Dec 12" */
    fun shortDate(iso: String): String = day(iso)?.format(shortDateFormat) ?: iso

    /** "Saturday" */
    fun weekday(iso: String): String = day(iso)?.format(weekdayFormat) ?: iso

    /** "Today" or "Tomorrow", from the server's today; null otherwise. */
    fun relative(iso: String, today: String): String? {
        val date = day(iso) ?: return null
        val now = day(today) ?: return null
        return when (ChronoUnit.DAYS.between(now, date)) {
            0L -> "Today"
            1L -> "Tomorrow"
            else -> null
        }
    }

    /** "Dec 12 – 13", "Dec 31 – Jan 1", or "Dec 12" for one day. */
    fun dateSpan(start: String, end: String): String {
        val first = day(start)
        val last = day(end)
        if (start == end || first == null || last == null) return first?.format(monthDay) ?: start
        val endText = if (first.month == last.month && first.year == last.year) last.dayOfMonth.toString() else last.format(monthDay)
        return "${first.format(monthDay)} – $endText"
    }

    /** How many days a tournament runs, counting both ends; 1 when unreadable. */
    fun days(start: String, end: String): Int {
        val first = day(start) ?: return 1
        val last = day(end) ?: return 1
        return (ChronoUnit.DAYS.between(first, last) + 1).toInt().coerceAtLeast(1)
    }

    /** "Due Dec 5", with the year only when it isn't today's, and whether it's past. */
    fun due(iso: String, today: String): Pair<String, Boolean> {
        val sameYear = iso.take(4) == today.take(4)
        val text = day(iso)?.format(if (sameYear) monthDay else monthDayYear) ?: iso
        return "Due $text" to (today.isNotEmpty() && iso < today)
    }

    /** "before the game", "during practice" */
    fun timing(timing: EventJob.Timing?, type: EventType): String? {
        if (timing == null || timing == EventJob.Timing.Unknown) return null
        return "${timing.name.lowercase(locale)} ${if (type == EventType.Game) "the game" else "practice"}"
    }
}

/** A row on the schedule: a tournament above its first day's games, or one event. */
sealed interface ScheduleItem {
    val key: String

    data class TournamentRow(val tournament: Tournament) : ScheduleItem {
        override val key get() = "tournament-${tournament.id}"
    }

    data class EventRow(val event: ScheduleEvent) : ScheduleItem {
        override val key get() = event.key
    }

    companion object {
        /**
         * Events in the server's order (date, then time), each tournament just
         * before its first day; one already under way goes at the top.
         * [leaving] is the event shown on its own above the list.
         */
        fun list(schedule: FamilySchedule, leaving: String?): List<ScheduleItem> {
            val items = mutableListOf<ScheduleItem>()
            val placed = mutableSetOf<String>()
            for (event in schedule.events) {
                for (tournament in schedule.tournaments) {
                    if (tournament.id !in placed && maxOf(tournament.startDate, schedule.today) <= event.date) {
                        items += TournamentRow(tournament)
                        placed += tournament.id
                    }
                }
                if (event.key != leaving) items += EventRow(event)
            }
            items += schedule.tournaments.filter { it.id !in placed }.map(::TournamentRow)
            return items
        }
    }
}

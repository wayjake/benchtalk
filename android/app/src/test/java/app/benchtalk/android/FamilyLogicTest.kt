package app.benchtalk.android

import app.benchtalk.android.api.ApiJson
import app.benchtalk.android.api.ApiTime
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.FamilySchedule
import app.benchtalk.android.api.Message
import app.benchtalk.android.app.PushRoute
import app.benchtalk.android.screens.family.MessageFormat
import app.benchtalk.android.screens.family.MessageMerge
import app.benchtalk.android.screens.family.ScheduleFormat
import app.benchtalk.android.screens.family.ScheduleItem
import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The family side's pure rules: push links, merging pages, schedule rows, words for times. */
class FamilyLogicTest {
    private val conversation = "0193a5b2-1c3d-7e4f-8a9b-0c1d2e3f4a5b"
    private val reply = "0193a5b2-1c3d-7e4f-8a9b-0c1d2e3f4a5c"

    // PushRoute: what a notification's url opens

    @Test fun pushLinksOpenTheirTab() {
        assertEquals(PushRoute.Schedule, PushRoute.parse("/family"))
        assertEquals(PushRoute.Schedule, PushRoute.parse(null))
        assertEquals(PushRoute.Messages(null, null), PushRoute.parse("/family/messages"))
        assertEquals(PushRoute.Messages(conversation, null), PushRoute.parse("/family/messages/$conversation"))
        assertEquals(PushRoute.Messages(conversation, reply), PushRoute.parse("/family/messages/$conversation?n=20&thread=$reply"))
        assertEquals(PushRoute.Todo, PushRoute.parse("/family/todo"))
        assertEquals(PushRoute.Finances, PushRoute.parse("/family/finances"))
        assertEquals(PushRoute.Feed(conversation), PushRoute.parse("/family/feed/$conversation"))
    }

    @Test fun anythingElseOpensOnTheWebOrNotAtAll() {
        // Not an id: the web page (like /family/messages/new)
        assertEquals(PushRoute.Web("/family/messages/new"), PushRoute.parse("/family/messages/new"))
        // A thread that isn't an id is dropped, the conversation still opens
        assertEquals(PushRoute.Messages(conversation, null), PushRoute.parse("/family/messages/$conversation?thread=x"))
        assertEquals(PushRoute.Web("/dashboard/teams"), PushRoute.parse("/dashboard/teams"))
        // Never another site
        assertEquals(PushRoute.Schedule, PushRoute.parse("https://evil.example/family"))
        assertEquals(PushRoute.Schedule, PushRoute.parse("//evil.example/family"))
    }

    @Test fun coachLinksGoToTheCoachSide() {
        val event = "01a27bbc-74a1-7015-ad4e-ceec79492624"
        val home = PushRoute.parse("/dashboard/team/abc2345") as PushRoute.Coach
        assertEquals("abc2345", home.teamCode)
        assertEquals(emptyList<String>(), home.rest)
        assertEquals(null, home.event)
        val page = PushRoute.parse("/dashboard/team/abc2345/rsvps/game/$event?x=1") as PushRoute.Coach
        assertEquals("game" to event, page.event)
        assertEquals("/dashboard/team/abc2345/rsvps/game/$event?x=1", page.url)
        // Not an event page: the coach side opens it on the web
        assertEquals(null, (PushRoute.parse("/dashboard/team/abc2345/rsvps/game/new") as PushRoute.Coach).event)
        assertEquals(null, (PushRoute.parse("/dashboard/team/abc2345/rsvps/lunch/$event") as PushRoute.Coach).event)
    }

    // MessageMerge: pages over what's loaded

    private fun message(id: String, body: String = id) =
        ApiJson.decodeFromString(Message.serializer(), """{"id":"$id","sender":{"id":"u","name":"Sam"},"body":"$body"}""")

    @Test fun theNewestPageReplacesFromItsFirstMessage() {
        val loaded = listOf(message("a"), message("b"), message("c"), message("d"))
        // c was deleted on the server; d changed
        val merged = MessageMerge.newest(listOf(message("b"), message("d", "edited"), message("e")), loaded)
        assertEquals(listOf("a", "b", "d", "e"), merged.map { it.id })
        assertEquals("edited", merged.first { it.id == "d" }.body)
        assertEquals(emptyList<Message>(), MessageMerge.newest(emptyList(), loaded))
    }

    @Test fun oneSentMessageKeepsEverything() {
        val loaded = listOf(message("a"), message("b"))
        assertEquals(listOf("a", "b", "c"), MessageMerge.newest(listOf(message("c")), loaded, keepingAll = true).map { it.id })
        assertEquals(loaded, MessageMerge.newest(emptyList(), loaded, keepingAll = true))
    }

    @Test fun anOlderPageGoesBeforeWithoutRepeats() {
        val loaded = listOf(message("c"), message("d"))
        assertEquals(listOf("a", "b", "c", "d"), MessageMerge.older(listOf(message("a"), message("b"), message("c")), loaded).map { it.id })
    }

    // ScheduleItem: tournaments before their first day

    private val schedule = ApiJson.decodeFromString(
        FamilySchedule.serializer(),
        """{"today":"2026-12-10","events":[
          {"key":"game-1","type":"game","id":"1","teamId":"t","date":"2026-12-11","title":"vs A"},
          {"key":"game-2","type":"game","id":"2","teamId":"t","date":"2026-12-12","title":"vs B"},
          {"key":"practice-3","type":"practice","id":"3","teamId":"t","date":"2026-12-15","title":"Practice"}],
          "tournaments":[{"id":"x","teamId":"t","name":"Winter Cup","startDate":"2026-12-12","endDate":"2026-12-13"},
                         {"id":"y","teamId":"t","name":"Under way","startDate":"2026-12-09","endDate":"2026-12-11"},
                         {"id":"z","teamId":"t","name":"Later","startDate":"2027-01-09","endDate":"2027-01-10"}]}""",
    )

    @Test fun tournamentsSitBeforeTheirFirstDay() {
        assertEquals(
            listOf("tournament-y", "game-1", "tournament-x", "game-2", "practice-3", "tournament-z"),
            ScheduleItem.list(schedule, leaving = null).map { it.key },
        )
        // The next game shown on its own isn't repeated in the list
        assertFalse(ScheduleItem.list(schedule, leaving = "game-1").any { it.key == "game-1" })
    }

    // ScheduleFormat: the field's wall clock, never converted

    @Test fun timesAndDays() {
        assertEquals("9:00 AM", ScheduleFormat.time("09:00"))
        assertEquals("12:30 PM", ScheduleFormat.time("12:30"))
        assertEquals("12:05 AM", ScheduleFormat.time("00:05"))
        assertNull(ScheduleFormat.time("25:00"))
        assertNull(ScheduleFormat.time("soon"))
        assertEquals("5:30 – 7:00 PM", ScheduleFormat.timeRange("17:30", "19:00"))
        assertEquals("11:00 AM – 1:00 PM", ScheduleFormat.timeRange("11:00", "13:00"))
        assertEquals("9:00 AM", ScheduleFormat.eventTime(EventType.Game, "09:00", "10:00"))
        assertEquals("SAT", ScheduleFormat.weekdayShort("2026-12-12"))
        assertEquals("Sat, Dec 12", ScheduleFormat.shortDate("2026-12-12"))
        assertEquals("Today", ScheduleFormat.relative("2026-12-12", "2026-12-12"))
        assertEquals("Tomorrow", ScheduleFormat.relative("2026-12-13", "2026-12-12"))
        assertNull(ScheduleFormat.relative("2026-12-14", "2026-12-12"))
        assertEquals("Dec 12 – 13", ScheduleFormat.dateSpan("2026-12-12", "2026-12-13"))
        assertEquals("Dec 31 – Jan 1", ScheduleFormat.dateSpan("2026-12-31", "2027-01-01"))
        assertEquals(2, ScheduleFormat.days("2026-12-12", "2026-12-13"))
        assertEquals("Due Dec 5" to true, ScheduleFormat.due("2026-12-05", "2026-12-10"))
        assertEquals("Due Jan 5, 2027" to false, ScheduleFormat.due("2027-01-05", "2026-12-10"))
    }

    // ApiTime and MessageFormat

    @Test fun serverTimesInEveryShape() {
        val at = Instant.parse("2026-11-28T19:05:00Z")
        assertEquals(at, ApiTime.parse("2026-11-28 19:05:00"))
        assertEquals(at, ApiTime.parse("2026-11-28T19:05:00Z"))
        assertEquals(at, ApiTime.parse("2026-11-28T19:05:00.000Z"))
        assertEquals(at, ApiTime.parse("2026-11-28T11:05:00-08:00"))
        assertNull(ApiTime.parse("yesterday"))
        assertNull(ApiTime.parse(null))
    }

    @Test fun messageTimesInThePhonesZone() {
        val zone = ZoneId.of("America/Los_Angeles")
        val now = Instant.parse("2026-12-10T20:00:00Z") // Thu Dec 10, 12:00 PM there
        val earlier = Instant.parse("2026-12-10T17:42:00Z")
        assertEquals("9:42 AM", MessageFormat.listTime(earlier, now, zone))
        assertEquals("today at 9:42 AM", MessageFormat.readTime(earlier, now, zone))
        val yesterday = Instant.parse("2026-12-09T23:00:00Z")
        assertEquals("Yesterday", MessageFormat.listTime(yesterday, now, zone))
        assertEquals("Yesterday 3:00 PM", MessageFormat.messageTime(yesterday, now, zone))
        assertEquals("Mon", MessageFormat.listTime(Instant.parse("2026-12-07T18:00:00Z"), now, zone))
        assertEquals("Nov 20", MessageFormat.listTime(Instant.parse("2026-11-20T18:00:00Z"), now, zone))
        // 1 AM UTC is still the day before in California
        assertTrue(MessageFormat.listTime(Instant.parse("2026-12-10T01:00:00Z"), now, zone) == "Yesterday")
    }
}

class LoopTwoLogicTest {
    private fun task(id: String, state: app.benchtalk.android.api.FamilyTask.State, confirmed: Boolean = false) =
        app.benchtalk.android.api.FamilyTask(id = id, taskId = id, teamId = "t", title = id, state = state, confirmed = confirmed)

    @org.junit.Test fun todoKeepsDoneBehindShowDone() {
        val open = task("a", app.benchtalk.android.api.FamilyTask.State.Open)
        val waiting = task("b", app.benchtalk.android.api.FamilyTask.State.Waiting)
        val done = task("c", app.benchtalk.android.api.FamilyTask.State.Done)
        val (current, finished) = app.benchtalk.android.screens.family.TodoLogic.split(listOf(open, done, waiting))
        org.junit.Assert.assertEquals(listOf(open, waiting), current)
        org.junit.Assert.assertEquals(listOf(done), finished)
    }

    @org.junit.Test fun onlyTheFamilysOwnCheckCanBeUndone() {
        val logic = app.benchtalk.android.screens.family.TodoLogic
        org.junit.Assert.assertFalse(logic.canUndo(task("a", app.benchtalk.android.api.FamilyTask.State.Open)))
        org.junit.Assert.assertTrue(logic.canUndo(task("b", app.benchtalk.android.api.FamilyTask.State.Waiting)))
        org.junit.Assert.assertTrue(logic.canUndo(task("c", app.benchtalk.android.api.FamilyTask.State.Done)))
        org.junit.Assert.assertFalse(logic.canUndo(task("d", app.benchtalk.android.api.FamilyTask.State.Done, confirmed = true)))
        org.junit.Assert.assertEquals("example.com", logic.linkLabel("https://www.example.com/form"))
    }

    @org.junit.Test fun kidNamesReadNaturally() {
        fun household(vararg names: String) = app.benchtalk.android.api.Household(teamId = "t", kids = names.map { app.benchtalk.android.api.Household.Kid(it, it) })
        val model = app.benchtalk.android.screens.settings.HouseholdModel
        org.junit.Assert.assertEquals("Ava", model.kidNames(household("Ava Lopez")))
        org.junit.Assert.assertEquals("Ava & Leo", model.kidNames(household("Ava Lopez", "Leo Lopez")))
        org.junit.Assert.assertEquals("Ava, Leo & Mia", model.kidNames(household("Ava Lopez", "Leo Lopez", "Mia Lopez")))
    }
}

class MediaPrepTest {
    @org.junit.Test fun scalesDownNeverUp() {
        val fit = app.benchtalk.android.feed.MediaPrep::fit
        org.junit.Assert.assertEquals(1280 to 960, fit(4032, 3024, 1280))
        org.junit.Assert.assertEquals(300 to 400, fit(3024, 4032, 400))
        org.junit.Assert.assertEquals(800 to 600, fit(800, 600, 1280))
    }

    @org.junit.Test fun heicBecomesJpeg() {
        val keeps = app.benchtalk.android.feed.MediaPrep::keepsItsType
        org.junit.Assert.assertTrue(keeps("image/jpeg"))
        org.junit.Assert.assertTrue(keeps("image/png"))
        org.junit.Assert.assertFalse(keeps("image/heic"))
        org.junit.Assert.assertFalse(keeps("image/heif"))
    }
}

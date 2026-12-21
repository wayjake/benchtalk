package app.benchtalk.android.screens.family

import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.EventJob
import app.benchtalk.android.api.FamilySchedule
import app.benchtalk.android.api.JobUpdated
import app.benchtalk.android.api.RsvpAnswer
import app.benchtalk.android.api.RsvpStatus
import app.benchtalk.android.api.ScheduleEvent
import app.benchtalk.android.api.familySchedule
import app.benchtalk.android.api.giveBackJobSpot
import app.benchtalk.android.api.setRsvp
import app.benchtalk.android.api.takeJobSpot
import app.benchtalk.android.app.AppModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/**
 * The family Schedule tab's data and its three actions. Calls go through
 * [AppModel.call], so a 401 or 426 from any of them signs out or shows the
 * update screen like everywhere else; other failures stay on this screen.
 */
class ScheduleModel(private val app: AppModel) {
    private val _schedule = MutableStateFlow<FamilySchedule?>(null)
    val schedule: StateFlow<FamilySchedule?> = _schedule.asStateFlow()

    /** Why the first load failed, when there's nothing to show. */
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)

    /** The last action that didn't work, shown until dismissed. */
    val actionError = MutableStateFlow<String?>(null)

    /** Jobs with a take or give-back on its way. */
    val busyJobs = MutableStateFlow<Set<String>>(emptySet())

    /** The latest tap per kid and event: an answer that comes back after a later tap is ignored. */
    private val rsvpTaps = mutableMapOf<String, Int>()
    private var tapCount = 0

    /** On first show, pull to refresh, and coming back to the foreground. A failure keeps what's on screen. */
    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val fresh = app.call { app.api.familySchedule() }
            // Sets only what changed, so a long list doesn't redraw mid-scroll
            if (_schedule.value != fresh) _schedule.value = fresh
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_schedule.value == null) loadError.value = failure.message
        } finally {
            loading.value = false
        }
    }

    // RSVP

    /** Shows the answer straight away, then saves it. On failure the earlier answer comes back, unless a newer tap is on its way. */
    suspend fun answer(status: RsvpStatus, playerId: String, event: ScheduleEvent) {
        val tapKey = "$playerId:${event.key}"
        val tap = ++tapCount
        rsvpTaps[tapKey] = tap
        val before = player(playerId, event.key)?.answer
        setAnswer(RsvpAnswer(status, byMe = true), playerId, event.key)
        try {
            app.call { app.api.setRsvp(playerId, event.type, event.id, status) }
            app.askForPushIfNew()
        } catch (failure: ApiFailure) {
            if (rsvpTaps[tapKey] != tap) return
            setAnswer(before, playerId, event.key)
            actionError.value = failure.message
        }
    }

    private fun player(playerId: String, eventKey: String) =
        _schedule.value?.events?.firstOrNull { it.key == eventKey }?.players?.firstOrNull { it.playerId == playerId }

    private fun setAnswer(answer: RsvpAnswer?, playerId: String, eventKey: String) {
        _schedule.update { schedule ->
            schedule?.copy(events = schedule.events.map { event ->
                if (event.key != eventKey) event
                else event.copy(players = event.players.map { if (it.playerId == playerId) it.copy(answer = answer) else it })
            })
        }
    }

    // Jobs

    /** "I'll do it". A 409 means someone else got there first: say so and reload. */
    suspend fun take(job: EventJob) = jobAction(job) { app.api.takeJobSpot(job.id) }

    /** "Can't do it". */
    suspend fun giveBack(job: EventJob) {
        val mine = job.mine ?: return
        jobAction(job) { app.api.giveBackJobSpot(job.id, mine.signupId) }
    }

    private suspend fun jobAction(job: EventJob, work: suspend () -> JobUpdated) {
        if (job.id in busyJobs.value) return
        busyJobs.update { it + job.id }
        try {
            val updated = app.call { work() }
            replace(job.id, updated.job)
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
            if (failure.code == ApiError.Code.Conflict) load()
        } finally {
            busyJobs.update { it - job.id }
        }
    }

    private fun replace(jobId: String, job: EventJob?) {
        _schedule.update { schedule ->
            schedule?.copy(events = schedule.events.map { event ->
                if (event.jobs.none { it.id == jobId }) event
                else event.copy(jobs = if (job == null) event.jobs.filter { it.id != jobId } else event.jobs.map { if (it.id == jobId) job else it })
            })
        }
    }
}

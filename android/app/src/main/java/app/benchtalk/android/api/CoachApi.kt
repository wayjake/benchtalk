package app.benchtalk.android.api

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.add

// The coach side's calls (docs/api/v1/README.md, "The coach side"). Each takes
// the team's id from /me's `staff`, never its code.

suspend fun ApiClient.teamHome(teamId: String): TeamHome = send("teams/$teamId/home", TeamHome.serializer(), signedIn = true)

suspend fun ApiClient.teamSchedule(teamId: String): TeamSchedule = send("teams/$teamId/schedule", TeamSchedule.serializer(), signedIn = true)

private fun eventPath(teamId: String, type: EventType, eventId: String) = "teams/$teamId/events/${type.path}/$eventId"

suspend fun ApiClient.staffEvent(teamId: String, type: EventType, eventId: String): StaffEvent =
    send(eventPath(teamId, type, eventId), StaffEvent.serializer(), signedIn = true)

/** Staff answering for a family */
suspend fun ApiClient.answerFor(teamId: String, type: EventType, eventId: String, playerId: String, status: RsvpStatus): StaffEvent = send(
    "${eventPath(teamId, type, eventId)}/rsvps",
    StaffEvent.serializer(),
    method = "PUT",
    body = buildJsonObject { put("playerId", playerId); put("status", status.wire) },
    signedIn = true,
)

private fun JobFields.json(): JsonObject = buildJsonObject {
    put("title", title.trim())
    details?.trim()?.takeIf { it.isNotEmpty() }?.let { put("details", it) }
    timing?.takeIf { it != EventJob.Timing.Unknown }?.let { put("timing", it.name.lowercase()) }
    put("mode", if (mode == EventJob.Mode.Assigned) "assigned" else "volunteer")
    put("spots", spots)
}

suspend fun ApiClient.addJob(teamId: String, type: EventType, eventId: String, fields: JobFields): StaffEvent =
    send("${eventPath(teamId, type, eventId)}/jobs", StaffEvent.serializer(), method = "POST", body = fields.json(), signedIn = true)

suspend fun ApiClient.editJob(teamId: String, type: EventType, eventId: String, jobId: String, fields: JobFields): StaffEvent =
    send("${eventPath(teamId, type, eventId)}/jobs/$jobId", StaffEvent.serializer(), method = "PATCH", body = fields.json(), signedIn = true)

suspend fun ApiClient.deleteJob(teamId: String, type: EventType, eventId: String, jobId: String): StaffEvent =
    send("${eventPath(teamId, type, eventId)}/jobs/$jobId", StaffEvent.serializer(), method = "DELETE", signedIn = true)

/** `who` is a key from `assignable`. 409 when it's full or they're already on it. */
suspend fun ApiClient.assignJob(teamId: String, type: EventType, eventId: String, jobId: String, who: String): StaffEvent = send(
    "${eventPath(teamId, type, eventId)}/jobs/$jobId/holders",
    StaffEvent.serializer(),
    method = "POST",
    body = buildJsonObject { put("who", who) },
    signedIn = true,
)

suspend fun ApiClient.unassignJob(teamId: String, type: EventType, eventId: String, jobId: String, signupId: String): StaffEvent =
    send("${eventPath(teamId, type, eventId)}/jobs/$jobId/holders/$signupId", StaffEvent.serializer(), method = "DELETE", signedIn = true)

/** `to` is "holders" (remind the people on it) or "volunteers" (ask families to take the open spots) */
suspend fun ApiClient.remindJob(teamId: String, type: EventType, eventId: String, jobId: String, to: String): StaffEvent = send(
    "${eventPath(teamId, type, eventId)}/jobs/$jobId/reminders",
    StaffEvent.serializer(),
    method = "POST",
    body = buildJsonObject { put("to", to) },
    signedIn = true,
)

suspend fun ApiClient.eventReminder(teamId: String, type: EventType, eventId: String): EventReminder =
    send("${eventPath(teamId, type, eventId)}/remind", EventReminder.serializer(), signedIn = true)

/** Never retried: a second send would message the families twice. */
suspend fun ApiClient.sendEventReminder(
    teamId: String,
    type: EventType,
    eventId: String,
    subject: String,
    body: String,
    push: Boolean,
    email: Boolean,
    families: List<String>,
): Reminded = send(
    "${eventPath(teamId, type, eventId)}/remind",
    Reminded.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("subject", subject.trim())
        put("body", body.trim())
        put("push", push)
        put("email", email)
        putJsonArray("families") { families.forEach { add(it) } }
    },
    signedIn = true,
    once = true,
)

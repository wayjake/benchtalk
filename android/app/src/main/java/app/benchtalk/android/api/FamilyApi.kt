package app.benchtalk.android.api

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

// The family side's calls and the ones every signed-in person makes
// (docs/api/v1/README.md). Each goes through ApiClient.send.

// Schedule (schedule.family, schedule.rsvp, schedule.jobs)

suspend fun ApiClient.familySchedule(): FamilySchedule = send("family/schedule", FamilySchedule.serializer(), signedIn = true)

suspend fun ApiClient.setRsvp(playerId: String, eventType: EventType, eventId: String, status: RsvpStatus): RsvpSaved = send(
    "rsvps",
    RsvpSaved.serializer(),
    method = "PUT",
    body = buildJsonObject {
        put("playerId", playerId)
        put("eventType", eventType.path)
        put("eventId", eventId)
        put("status", status.wire)
    },
    signedIn = true,
)

/** "I'll do it". A 409 means someone else got there first. */
suspend fun ApiClient.takeJobSpot(jobId: String): JobUpdated = send("jobs/$jobId/spots", JobUpdated.serializer(), method = "POST", signedIn = true)

/** "Can't do it" */
suspend fun ApiClient.giveBackJobSpot(jobId: String, signupId: String): JobUpdated =
    send("jobs/$jobId/spots/$signupId", JobUpdated.serializer(), method = "DELETE", signedIn = true)

// Messages (messages.inbox, messages.thread, messages.reactions, announcements.got-it)

suspend fun ApiClient.familyConversations(): ConversationList = send("family/conversations", ConversationList.serializer(), signedIn = true)

/** The private thread with a staff member the family hasn't written to yet, made the first time. */
suspend fun ApiClient.openConversation(teamId: String, staffId: String): ConversationOpened = send(
    "family/conversations",
    ConversationOpened.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("teamId", teamId)
        put("staffId", staffId)
    },
    signedIn = true,
)

/** The newest top-level messages, or the ones before [before] when paging back. */
suspend fun ApiClient.messages(conversationId: String, before: String? = null, limit: Int = 30): ConversationPage = send(
    "conversations/$conversationId/messages",
    ConversationPage.serializer(),
    signedIn = true,
    query = buildMap {
        put("limit", limit.toString())
        if (before != null) put("before", before)
    },
)

suspend fun ApiClient.replies(conversationId: String, messageId: String): ThreadReplies =
    send("conversations/$conversationId/messages/$messageId/replies", ThreadReplies.serializer(), signedIn = true)

/** [clientId] stays the same across retries, so a retried send posts once. */
suspend fun ApiClient.sendMessage(conversationId: String, body: String, clientId: String, replyTo: String?): MessageUpdated = send(
    "conversations/$conversationId/messages",
    MessageUpdated.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("body", body)
        put("clientId", clientId)
        if (replyTo != null) put("replyTo", replyTo)
    },
    signedIn = true,
)

/** Adds the reaction, or takes it back. */
suspend fun ApiClient.react(conversationId: String, messageId: String, emoji: String): MessageUpdated = send(
    "conversations/$conversationId/messages/$messageId/reactions",
    MessageUpdated.serializer(),
    method = "POST",
    body = buildJsonObject { put("emoji", emoji) },
    signedIn = true,
)

/** Got it on an announcement. */
suspend fun ApiClient.acknowledge(conversationId: String, messageId: String): MessageUpdated =
    send("conversations/$conversationId/messages/$messageId/ack", MessageUpdated.serializer(), method = "POST", signedIn = true)

suspend fun ApiClient.deleteMessage(conversationId: String, messageId: String): MessageUpdated =
    send("conversations/$conversationId/messages/$messageId", MessageUpdated.serializer(), method = "DELETE", signedIn = true)

/** Everything in it counts as read. Only while the person is looking at it. */
suspend fun ApiClient.markRead(conversationId: String) {
    send<Unit>("conversations/$conversationId/read", null, method = "POST", signedIn = true)
}

/** Counts as unread until it's opened again. Leave without posting /read after it. */
suspend fun ApiClient.markUnread(conversationId: String) {
    send<Unit>("conversations/$conversationId/unread", null, method = "POST", signedIn = true)
}

// Report, block, terms (messages.report-block, account.terms)

/** [kind]: message, post, comment or user. */
suspend fun ApiClient.report(kind: String, targetId: String, reason: ReportReason): Created = send(
    "reports",
    Created.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("kind", kind)
        put("targetId", targetId)
        put("reason", reason.wire)
    },
    signedIn = true,
)

suspend fun ApiClient.blocked(): BlockedPeople = send("blocks", BlockedPeople.serializer(), signedIn = true)

suspend fun ApiClient.setBlocked(userId: String, blocked: Boolean) {
    send<Unit>(
        "blocks",
        null,
        method = "POST",
        body = JsonObject(mapOf("userId" to JsonPrimitive(userId), "blocked" to JsonPrimitive(blocked))),
        signedIn = true,
    )
}

suspend fun ApiClient.acceptTerms(version: String) {
    send<Unit>("terms", null, method = "POST", body = buildJsonObject { put("version", version) }, signedIn = true)
}

// Settings (account.settings, schedule.calendar-feed, account.delete)

suspend fun ApiClient.account(): Account = send("account", Account.serializer(), signedIn = true)

suspend fun ApiClient.updateName(name: String): Account =
    send("account", Account.serializer(), method = "PATCH", body = buildJsonObject { put("name", name) }, signedIn = true)

suspend fun ApiClient.setNotification(kind: String, channel: NotificationChannel, on: Boolean): Account = send(
    "account/notifications",
    Account.serializer(),
    method = "PUT",
    body = buildJsonObject {
        put("kind", kind)
        put("channel", channel.wire)
        put("on", on)
    },
    signedIn = true,
)

suspend fun ApiClient.resetCalendar(): Account = send("account/calendar/reset", Account.serializer(), method = "POST", signedIn = true)

suspend fun ApiClient.deletePlan(): AccountDeletePlan = send("account/delete", AccountDeletePlan.serializer(), signedIn = true)

suspend fun ApiClient.deleteAccount() {
    send<Unit>("account/delete", null, method = "POST", body = buildJsonObject { put("confirm", true) }, signedIn = true)
}

// Push (account.push)

/** This phone's FCM token, sent whenever Firebase hands one over and on launch. */
suspend fun ApiClient.savePushToken(token: String) {
    send<Unit>("push/device", null, method = "PUT", body = buildJsonObject { put("token", token) }, signedIn = true)
}

/** Turning notifications off in the app. */
suspend fun ApiClient.forgetPushToken(token: String) {
    send<Unit>("push/device", null, method = "DELETE", body = buildJsonObject { put("token", token) }, signedIn = true)
}

/** One notification to this phone only, with Google's answer. */
suspend fun ApiClient.sendTestPush(): PushTestResult = send("push/test", PushTestResult.serializer(), method = "POST", signedIn = true)

// To do (tasks.family)

suspend fun ApiClient.familyTasks(): FamilyTasks = send("family/tasks", FamilyTasks.serializer(), signedIn = true)

/** The family's Done, or taking their own check back. Answers with the list. */
suspend fun ApiClient.setTaskDone(task: FamilyTask, done: Boolean): FamilyTasks = send(
    "family/tasks",
    FamilyTasks.serializer(),
    method = "PUT",
    body = buildJsonObject {
        put("taskId", task.taskId)
        put("playerIds", kotlinx.serialization.json.JsonArray(task.playerIds.map(::JsonPrimitive)))
        put("done", done)
    },
    signedIn = true,
)

// Finances (finances.family)

suspend fun ApiClient.familyFinances(): FamilyFinances = send("family/finances", FamilyFinances.serializer(), signedIn = true)

/**
 * "I sent a payment". [amount] goes as typed (the server reads it without
 * floats); [clientKey] is made once per form and kept across retries.
 */
suspend fun ApiClient.claimPayment(teamId: String, amount: String, method: String, note: String, clientKey: String): FamilyFinances = send(
    "family/finances/claims",
    FamilyFinances.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("teamId", teamId)
        put("amount", amount)
        put("method", method)
        put("note", note)
        put("clientKey", clientKey)
    },
    signedIn = true,
)

suspend fun ApiClient.cancelClaim(claimId: String): FamilyFinances =
    send("family/finances/claims/$claimId", FamilyFinances.serializer(), method = "DELETE", signedIn = true)

// Your family (roster.household)

suspend fun ApiClient.households(): Households = send("family/household", Households.serializer(), signedIn = true)

suspend fun ApiClient.addToHousehold(teamId: String, name: String, email: String): HouseholdSaved =
    household(buildJsonObject { put("teamId", teamId); put("action", "add"); put("name", name); put("email", email) })

suspend fun ApiClient.inviteToHousehold(teamId: String, email: String): HouseholdSaved =
    household(buildJsonObject { put("teamId", teamId); put("action", "invite"); put("email", email) })

suspend fun ApiClient.removeFromHousehold(teamId: String, email: String): HouseholdSaved =
    household(buildJsonObject { put("teamId", teamId); put("action", "remove"); put("email", email) })

private suspend fun ApiClient.household(body: JsonObject): HouseholdSaved =
    send("family/household", HouseholdSaved.serializer(), method = "POST", body = body, signedIn = true)

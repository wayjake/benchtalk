# BenchTalk API v1

The JSON API the native apps call. The iOS app (`ios/`) and Android app (`android/`) code against this file and the responses in `fixtures/`, which were captured from the real server with the demo team (`scripts/demo/`). Server code: `app/routes/api.v1.*.ts`, `app/utils/api.server.ts`, and the pure rules in `app/utils/api-client.ts` and `app/utils/features.ts`.

Base URL: `https://<host>/api/v1`. Locally, a worktree's dev server, such as `http://localhost:5174/api/v1`.

## Every request

| Header | Value |
|---|---|
| `BenchTalk-Client` | **Required on every call.** `ios/1.4.0 (52)`: platform (`ios` or `android`), marketing version (up to three numbers), build number in brackets (optional). Missing or malformed gets `400 client_required`. |
| `Authorization` | `Bearer bt1_…` on routes that need a sign-in. |
| `Content-Type` | `application/json` on POSTs. |

Every response carries `BenchTalk-API-Version: 1` and `Cache-Control: no-store`. The server never redirects.

## Errors

Any status other than 2xx has this body:

```json
{ "error": { "code": "invalid_credentials", "message": "That email and password don't match." } }
```

`message` is written for people: show it as is. Branch on `code`, never on `message`:

| Status | `code` | What the app does |
|---|---|---|
| 400 | `client_required` | A bug in the app: the header is missing. |
| 400 | `bad_request` | A bug in the app, or a field the person left empty. |
| 400 | `code_invalid` | Wrong or expired email code; show `message` (it counts tries left). |
| 401 | `unauthorized` | The token is missing, expired or revoked. Clear it and go to sign-in. |
| 401 | `invalid_credentials` | Wrong email or password. |
| 403 | `forbidden` | Signed in, but this person can't do that here (only staff post in this channel, a block). Show `message`. |
| 404 | `not_found` | No such endpoint or record. |
| 405 | `method_not_allowed` | Wrong HTTP method. |
| 409 | `conflict` | Someone else got there first (the last job spot just went). Show `message` and reload. |
| 426 | `upgrade_required` | This app version is below `minSupported`. Show the update screen, linking `storeUrl` when it isn't null. |
| 429 | `too_many_attempts` | Ten wrong passwords for that email in 15 minutes, on the web and in the apps together. Offer the emailed code. |
| 500 | `server_error` | Show `message`, and offer to try again. |

## Endpoints

### `GET /config`: no sign-in, answers outdated apps too

Call it on launch and whenever the app comes back to the foreground. It's the only call an app below `minSupported` still gets an answer from, so the update screen can learn `storeUrl`. Fixture: `config.json`.

- `client.status`: `ok`, `update_available` (offer the update, don't block) or `update_required` (block with the update screen).
- `links`: `privacy`, `terms`, `support` and `deleteAccount` web pages. Both stores require the privacy policy inside the app: link these from Settings, and `deleteAccount` from the account deletion screen as a fallback.
- `features`: every feature id in the parity catalog (`app/utils/features.ts`) with `true` or `false` for this platform and version. Show a feature only when its id is `true`. Treat an id the app doesn't know as `false`, and a missing id as `false`.

### `POST /auth/password`

`{ "email": "...", "password": "...", "deviceName": "Sam's iPhone" }` → `200`: a token. Fixture: `auth-token.json`. For coaches, and for anyone who has a password. Errors: `invalid_credentials`, `too_many_attempts`.

### `POST /auth/email-code`

`{ "email": "..." }` → `202 { "sent": true }`, whether or not the email is on a roster, so the endpoint can't be used to look people up. The email holds a 6-digit code (also in its subject, so it shows on the lock screen) and a sign-in link for the app, `https://www.benchtalk.app/app/sign-in/<token>` (`POST /auth/link`). Asked for on the web, the same email links to `/user/magic-link/<token>` instead, which the app never claims, so it always opens the browser. Outside production with email not configured, the response also has `devCode` and `devLink`.

### `POST /auth/link`

`{ "token", "deviceName"? }` → the same as the code's verify: `{ token, expiresAt, user }`. `token` is the last part of an `/app/sign-in/<token>` link, which the app gets as a Universal Link when someone taps it in Mail. Once only, within 20 minutes, and asking for a new code or link stops the old one. Used or expired: `400 code_invalid`. Someone already signed in on the phone is asked before the app signs them out and uses it. On a phone without the app, or a computer, the link opens the web's page and signs in there. Fixture: `auth-token.json`. Feature `auth.email-link`.

### `POST /auth/email-code/verify`

`{ "email": "...", "code": "123456", "deviceName": "..." }` → `200`: a token (same shape as password). Five wrong codes burn the code. The first sign-in creates the parent account and links every kid whose contacts list that email, exactly as the web's code step does. Error: `code_invalid`.

### `POST /auth/logout` (signed in)

→ `204`. Revokes this device's token only.

### `GET /me` (signed in)

Who is signed in and where they belong. Fixtures: `me-staff.json` (coach), `me-family.json` (parent).

- `terms`: `{ version, accepted }`; see `POST /terms`.
- `staff`: teams they coach that aren't archived, each with `code` (the short code every team URL uses) and `isOwner`.
- `family`: their current kids, one row per kid per team. Guests past their last day are already left out.
- Someone can be in both. The app chooses its coach or family side from these two lists, never from a role field. If both are empty, the person has nothing to open yet: show a screen that says so.

### Family schedule (signed in)

The family side's Schedule tab: features `schedule.family`, `schedule.rsvp` and `schedule.jobs`. The rules are the web family schedule's, shared in `app/utils/family-schedule.server.ts`; the response shape is `app/utils/family-schedule.ts` (unit tested).

#### `GET /family/schedule`

Every game, practice and tournament from today on, on every team the person has kids on. Fixture: `family-schedule.json` (Maria Lopez, two kids on the Riverside Rockets). Someone with no kids gets empty lists, not an error.

- `today`: the server's today (`YYYY-MM-DD`, Pacific). Use it, not the phone's clock, for "Today" and "Tomorrow".
- `kids`: as in `/me`'s `family`, plus `teamCode`.
- `guestTeams`: `{ teamId, teamName, lastDay }` for a team where the family is only a guest: nothing after `lastDay` is listed. Say so above the list.
- `tournaments`: `{ id, teamId, name, startDate, endDate, location, notes, games }`, where `games` counts this list's games in it. Show it above its first day (or at the top once under way); its games follow as their own events, each naming it in `tournament`.
- `events`, by date and time:
  - `type` (`game` or `practice`, map others to unknown), `date`, `time` and `endTime` (`HH:MM`, 24-hour, wall clock at the field; null when not set), `title` ("vs Galaxy" or "Practice"), `location`, `homeAway`, `notes` (what families see), `arriveBy` (`HH:MM` or null), `cancelled`, `tournament` (`{ id, name }` or null).
  - `canAnswer`: RSVPs and job spots can still change (not cancelled, not past). Hide the buttons when false.
  - `players`: the family's kids on this event, each with `answer: { status, byMe, byName } | null`. `status` is `yes`, `maybe` or `no` (Going, Maybe, Can't go). `byName` is the first name of whoever answered when it wasn't this person (the other parent, or a coach). A guest drops out of events after their last day.
  - `changes`: what changed since staff last told families, one entry per detail: `{ field: "date" | "time" | "location" | "arriveBy", was }`, and `wasEnd` for `time`. `was` is the old value, and null means there wasn't one. Show the old value crossed out beside the new one, with a Changed badge. Empty when nothing is marked, and always on cancelled events.
  - `jobs`: `{ id, title, details, timing, mode, spots, openSpots, holders: [{ signupId, label, mine }], canTake, canGiveBack }`. `timing` is `before`, `during`, `after` or null; `mode` is `volunteer` or `assigned` ("Coaches will assign" while spots are open). Show I'll do it only when `canTake`, and Can't do it only when `canGiveBack` (on the holder that's `mine`).
- `nextGameKey`: the `key` of the game to show as Next game, or null. It's the first game not cancelled and not over: a game today stays next until it ends (its format's length after the start: 60, 75 or 90 minutes; 1 hour for practices without an end; a game with no time stays all day), then the one after takes its place. Today's earlier events stay in `events`. Use this, not the first game in the list (added 2026-12-19).

#### `PUT /rsvps`

`{ "playerId", "eventType": "game" | "practice", "eventId", "status": "yes" | "maybe" | "no" }` → `200 { "rsvp": { playerId, eventType, eventId, status, byMe: true, byName: null } }`. Fixture: `rsvp-saved.json`. Only for their own kid on that kid's team, before the event, not cancelled. Answering Can't go pushes the team's staff. Error: `bad_request` with a message to show.

#### `POST /jobs/:jobId/spots` and `DELETE /jobs/:jobId/spots/:signupId`

`POST` with `{ "playerId"? }` → `201 { "job" }`: "I'll do it" on a volunteer job. The family's spot is kept under `playerId` (one of their kids on that team), or their first kid there when it's left out. Fixture: `job-spot-taken.json`. A full job, or one the family is already on, is `409 conflict` (fixture `error-conflict.json`): show the message and reload.

`DELETE` → `200 { "job" }`: "Can't do it", giving back a spot the family holds. Staff get a push. `404 not_found` when the signup isn't on that job.

Both answer with the job as it is now, in the same shape as in the schedule (`null` if it was deleted meanwhile), so the app can update the one card.

### Messages (signed in)

The family side's Messages tab: features `messages.inbox`, `messages.thread`, `messages.reactions` and `announcements.got-it`. Access is the web's (`getConversationAccess` in `app/utils/messages.server.ts`); the JSON is built in `app/utils/conversation-json.ts` (unit tested), which the web family thread also uses for its words and send rules. There's no realtime in the apps yet: reload on pull, on coming back to the foreground and after sending, and poll while a thread is on screen.

#### `GET /family/conversations`

`200 { "conversations": [...] }`, in the web's order: per team, the team chat and its channels, then private threads and groups by latest message, then staff the family hasn't written to yet. Fixture: `family-conversations.json` (Jordan Kim).

- `id`, `kind` (`team`, `direct`, `group` or `channel`; map others to unknown), `teamId`, `teamName`, `title`, `subtitle`, `lastMessageAt`, `lastMessagePreview`, `unread`.
- `staffRole` (`coach`, `assistant-coach`, `team-manager` or null): a private thread's staff member, shown as a badge.
- `audience` (channels only: `everyone`, `staff`, `families`, `private`). A channel's `title` is its bare name; put `#` in front.
- `id` is null for a staff member they haven't written to yet, and `start` is `{ teamId, staffId }`: open it with `POST /family/conversations`. Otherwise `start` is null.

#### `POST /family/conversations`

`{ "teamId", "staffId" }` → `201 { "id" }`: the private thread with that staff member, made the first time. Fixture: `conversation-opened.json`. `404` when they aren't on that team's staff; `403 forbidden` across a block.

`{ "teamId", "keys", "name"? }` → `201 { "id" }`, from the New message picker (`GET /family/people`, keys from its `people`): one staff member and no name opens the private thread with them; anyone else, or any pick with a name, is a group chat that only its members read (staff included: coaches don't see a parents-only group). The same people again, unnamed, open the same group; a named group is new each time, so don't retry this call on your own. A refusal (someone no longer on the team, a block, too many people) is `400` with the message to show; `404` for a team without their kids.

#### `GET /teams/:teamId/conversations` (staff)

`200 { "conversations", "emailsToSort", "openReports", "archivedChannels", "webPaths" }`: a staff member's Messages list, as the web's (`listCoachConversations`): the team chat and the channels they can read, then their own private threads with families and their groups, by latest message. Never another staff member's private threads. Rows are the same as `/family/conversations`, plus `emailOnly` (true for a family not on the app yet: what's sent there goes by email when ticked; false on the family side). `start` is always null here. `emailsToSort` counts emails that came in for no clear family; sort them with `GET /teams/:teamId/emails-to-sort` (builds before 0.20.0 send people to the web's `webPaths.messages`). `openReports` counts reports no staff member has handled yet; show them with `GET /teams/:teamId/reports` (from 0.21.0). `archivedChannels` (`[{ "id", "name" }]`, by name) are the read-only channels they can see, left out of `conversations`; open one to read it, and unarchive it from its people panel. `webPaths.newChannel` is the web's New channel, for builds before 0.18.0. Fixture: `team-conversations.json` (Sam Ortega; its `archivedChannels` row is illustrative, as the demo seeds none). `404` for anyone not on the team's staff.

#### `POST /teams/:teamId/conversations` (staff)

`{ "keys", "name"? }` → `201 { "id" }`, from `GET /teams/:teamId/people`: one family and no name opens this staff member's private thread with them (made the first time; the same family again opens the same one); anyone else, or any pick with a name, is a group chat only its members can read. A refusal is `400 bad_request` with a message to show. Fixture: `conversation-opened.json`.

#### `GET /teams/:teamId/channels` and `POST /teams/:teamId/channels` (staff)

`GET` → `200 { "audiences", "limits" }`: what the New channel form needs. `audiences` are the four kinds of channel in the web's words, `[{ "value": "everyone" | "staff" | "families" | "private", "label", "detail", "picks", "familiesOnly" }]`: `picks` when it's made of people you pick, `familiesOnly` for staff plus picked families (pick families only; all staff are in it). `limits` is `{ "name": 60, "topic": 140 }`. Fixture: `team-channels.json`.

`POST { "name", "topic"?, "audience", "staffOnlyPosts", "keys" }` → `201 { "id" }`: makes the channel, as the web's New channel (`createChannel`). `keys` come from `GET /teams/:teamId/people` and count only for `families` (families) and `private` (anyone; you're always in a private one). A refusal (no name, a name already used on the team, someone picked who's left) is `400 bad_request` with the message to show. `404` for anyone not on the team's staff.

#### `GET /teams/:teamId/people` (staff)

→ `200 { "teamId", "people" }`: who a staff member can start a conversation with, the rest of the staff first, then the families (or players). Same shape as `/family/people`; families are keyed by an opaque hash, never an email.

#### `GET /family/people?teamId=<id>`

→ `200 { "teamId", "people" }`: who a family can start a conversation with on that team (their first team without `teamId`), the team's staff first, then the other families, or players on an adult team. Fixture: `family-people.json`. Each is `{ "key", "kind": "staff" | "family", "name", "detail", "role", "onApp", "player" }`; a family's `key` is an opaque hash, never an email. A family not on the app (`onApp` false) can be picked: they see the group once they join. `404` for a team without their kids.

#### `GET /conversations/:id/people` and `POST /conversations/:id/people`

Who's in a group chat or channel, as the web's people panel shows a family. Load it when the panel opens, not with each page of messages. `404` for a private thread or the team chat.

- A group: `{ "kind": "group", "name", "members", "canManage", "canLeave", "addable" }`. Fixture: `group-people.json`. `name` is null until someone names it (the thread's `title` then lists who's in it). Each member is `{ "id", "userId", "name", "detail", "role", "pending", "you", "organizer" }`; `pending` is a family not on the app yet. Only the organizer (`canManage`: whoever started it while they're in it, otherwise the longest-standing member) renames it and adds or removes people, and only they get `addable` (picker options, as above).
- A channel: `{ "kind": "channel", "name", "topic", "summary", "staffOnlyPosts", "archived", "members", "canLeave", "canManage", "audience", "audienceLabel", "addable" }`, and `audiences` for staff. Fixtures: `channel-people.json` (a family), `channel-people-staff.json` (staff). `members` lists the picked families or people in a channel that has them, otherwise it's empty and `summary` says who reads it ("Everyone on the team"). `canLeave` is true only for someone picked into it. `canManage` is true for staff (any of them, as on the web's ChannelPanel); only then are `audience`, `audienceLabel`, `addable` (who could be added; empty while archived) and `audiences` (as in `GET /teams/:teamId/channels`) filled in. A family gets null, null, `[]` and no `audiences`.

Staff and families both use it; a channel reads as the web's thread shows it on that person's side.

`POST` takes `{ "action": "rename", "name" }` (empty clears it), `{ "action": "add", "keys" }`, `{ "action": "remove", "memberId" }` or `{ "action": "leave" }` and answers with the group or channel again, or `{ "left": true }` once you've left (close the thread: its messages answer `404` from then on). `403 forbidden` for a change only the organizer can make; other refusals are `400` with the message to show.

In a channel, a family can only `leave` (anything else is `403`). Staff also have the web's `channel*` intents (`handleChannelAction`): `{ "action": "save", "name", "topic"?, "audience", "staffOnlyPosts" }` (all of it, as the web's edit form: making it private keeps you in it, and the member rows stay when the audience changes), `add` and `remove` as for a group (`add` takes families only in a `families` channel), `{ "action": "archive" }` and `{ "action": "unarchive" }`. An archived channel only unarchives; anything else is `400` ("Unarchive the channel to change it"). Each answers with the channel again. `save`, `archive` and `unarchive` on a group are `400`.

#### `GET /conversations/:id/messages?before=<messageId>&limit=30`

`200 { "conversation", "messages", "hasOlder", "receipts" }`. Fixture: `conversation-messages.json` (the team chat, with an announcement, reactions, a thread and read receipts).

- `messages` are the newest top-level messages, oldest first; replies live under them (`thread`). Page back with `before` set to the oldest id you have. `limit` is 1 to 100.
- `conversation`: `id`, `kind`, `teamId`, `teamName`, the words to show (`title` and `subtitle` for the top, `placeholder` for the box, `emptyText`), `staffRole` (private threads), `reactions` (the emoji people can pick), and:
  - `canPost`: can start a message. False in a channel where only staff post: show `postNote` instead of the box, and still allow replies in threads.
  - `canReply`: can reply in threads and react. When false, show `readOnly` (their staff member left the team, the channel is archived) instead of the box.
  - `side`: `staff` or `parent`, which side of the conversation this person is on. A coach who is also a parent on the team is `staff` in the team chat.
  - `delivery`: staff in a private thread only, else null: `{ "email", "pushReady", "emailConfigured" }`. Offer an Email switch on top-level messages (not replies) when `email` isn't null and `emailConfigured` is true. Start it on when `pushReady` is false (the family wouldn't otherwise see it soon), as the web's "Send by email". Fixture: `conversation-messages-staff.json` (a family not on the app).
  - `family`: staff in a private thread only, else null: `{ "email", "notes" }`, the email the family's coach notes are kept under (`GET /teams/:teamId/family-notes?family=`) and how many there are. It's the thread's family email, or its parent's account email.
- Each message: `id`, `parentId` (null at the top level), `clientId`, `sender: { id, name, role }` (`id` is null for an email reply from a family not on the app; `role` is their staff role or null), `mine`, `body`, `createdAt`, `deleted` (its sender deleted it: show a placeholder, kept while replies hang under it), `viaEmail`, `reactions: [{ emoji, count, mine, names }]`, `thread: { count, lastAt, names } | null`, and:
  - `announcement: { id, subject, ask, acknowledged } | null`. Show Got it when `ask` is `ack` and `acknowledged` is false.
  - `eventNotice`: a schedule change's card (the event before and after, or cancelled or back on), shaped as `EventNotice` in `app/utils/event-notice.ts`. `taskNotice`: a task reminder's card, `{ items: [{ taskId, title, dueDate, kidNames }], more }`. Both null on other messages.
  - `canDelete` (your own message in a private thread) and `canReport` (anyone else's). Offer Block on a reported message when `sender.id` isn't null.
  - `email`: your own message's email copy, else null: `{ "sentTo", "error" }`. `sentTo` once it went out; `error` (why) when it didn't. Offer Try again (`POST .../email`) while `error` is set. Never set on anyone else's message.
- `receipts`: who has read how far, for read receipts (as on the web, `utils/read-receipts.ts`): `{ "kind", "participants", "readers": [{ "userId", "name", "upTo", "marks": [{ "upTo", "at" }] }] }`. One summary for the whole conversation, not per message. A message's readers are everyone but its sender whose `upTo` is at or past its id (ids sort by time as text); each read it at the first mark at or past it, or has no time (`marks` is empty for reads from before times were kept). `at` comes in either of the server's timestamp forms. Show nothing when `participants` is under 2 (nobody else on the app could read it). Your own messages get one tick once sent and two once someone has read them. Tapping a message shows "Read today at 3:42 PM" (or "Not read yet") in a private thread, on your own messages only, and "Seen by N" with each name and time in a group, channel or the team chat, on any message. Replies show none.
- Loading doesn't mark anything read: see `/read`. Your own read shows in `receipts` only after `/read`, so load the page again once it's answered.

#### `GET /conversations/:id/messages/:messageId/replies`

`200 { "conversation", "root", "replies" }`: one thread, oldest first. A reply's id finds its root too. Fixture: `conversation-replies.json`.

#### `POST /conversations/:id/messages`

`{ "body", "clientId"?, "replyTo"?, "email"? }` → `201 { "message" }`. Fixture: `message-sent.json` (a reply under the announcement).
- `email: true` also emails it to the family (the header's `delivery`): staff in a private thread, top-level messages only; ignored for anyone else and for replies. A failed email doesn't fail the send: the message comes back with `email.error`.
- `replyTo` puts it in the thread under that message.
- `clientId` (8 to 64 letters, digits and dashes, new for each message, kept across retries) makes a retried send post once: the server answers with the message it already has.
- Errors: `403 forbidden` when `canPost` (or for a reply, `canReply`) is false; `400 bad_request` for an empty message or words BenchTalk doesn't allow. Show `message`.
- Before someone's first message, ask for the terms (`POST /terms`).

#### `POST /conversations/:id/messages/:messageId/reactions`

`{ "emoji" }` → `200 { "message" }`: adds the reaction, or takes it back if they already had it, and answers with the message as it is now. Fixture: `message-reacted.json`. `emoji` must be one of the conversation's `reactions`.

#### `POST /conversations/:id/messages/:messageId/ack`

→ `200 { "message" }`: Got it on an announcement, for the whole family. Answering again is fine. Fixture: `message-acknowledged.json`. `404` when it isn't an announcement sent to this family.

#### `DELETE /conversations/:id/messages/:messageId`

→ `200 { "message" }`: deletes your own message (`canDelete`). `message` is its placeholder while replies hang under it, or null once it's gone.

#### `POST /conversations/:id/messages/:messageId/email`

→ `200 { "message" }`: emails your message again after its email didn't go out (`email.error`), as the web's Try again. The message comes back with `email` as it is now. `404` for anyone else's message, a reply, or one already emailed.

#### `POST /conversations/:id/unread`

→ `204`. Mark unread: the conversation counts as unread for you everywhere until the next `/read`. It never moves your read marker, so others' read receipts stay. Leave the thread without posting `/read` after it.

#### `POST /conversations/:id/done` (staff)

`{ "done": true|false }` → `204`. Mark done, as the announcement tracker's family card: `true` clears the family's "Reply waiting", `false` brings it back. Only for staff in their own private thread with a family; `404` otherwise.

#### `POST /conversations/:id/read`

→ `204`. Everything in the conversation, replies too, counts as read. Call it when the person is looking at the thread (on opening it, and when new messages arrive while it's on screen), never from a background refresh.

#### `GET /teams/:teamId/emails-to-sort` (staff)

`200 { "emails", "families", "words" }`: feature `messages.email-sorting`. Emails that came in for no clear family, usually sent from another address, newest first (at most 50), as the web's "Emails to sort" card (`app/utils/emails-to-sort.server.ts`, JSON in `sorting-json.ts`). Any staff member sees the team's; admins also see email that matched no team. Fixture: `team-emails-to-sort.json` (the demo's two).

- Each email: `id`, `from` (the sender's name, or their address), `fromEmail`, `subject` (or null), `preview` (the start of what they wrote, quoted text left out, at most 280 characters), `receivedAt`, `verified` (false: SPF/DKIM/DMARC didn't pass, so it could be anyone; say "Sender not verified") and `autoReply`.
- `families`: `[{ "email", "label" }]` by label, to move an email to.
- `words`: `intro`, `pick` ("Which family?"), `empty` and `noFamilies`, in the team's words.

`404` for anyone not on the team's staff.

#### `POST /teams/:teamId/emails-to-sort/:emailId` (staff)

- `{ "action": "move", "familyEmail" }` → `200 { "conversationId" }`: puts the email in this staff member's own private thread with that family (whoever sorts it answers it), made the first time, as the web's Move. Open the thread with the id. `400` for a family not on the team.
- `{ "action": "ignore" }` → `200 { "ignored": true }`: leaves it out of the list for good.

`404` when the email is gone (sorted or ignored already, or not one this person can see) or for anyone not on the staff.

#### `GET`, `POST /teams/:teamId/family-notes` and `DELETE /teams/:teamId/family-notes/:noteId` (staff)

Coaches' private notes on a family, keyed by the family's email as on the web (`FamilyNotes`): a private thread's `conversation.family.email`, or an announcement recipient's `email`. Families never get them. Fixture: `team-family-notes.json` (the Lopez family, as Sam).

- `GET ?family=<email>` → `200 { "family", "notes", "max", "words" }`. `notes` newest first, each `{ "id", "body", "createdAt", "authorName", "mine" }`; `max` is the longest note kept (2000 characters); `words` has `title`, `empty` and `placeholder`.
- `POST { "family", "body" }` → `201`, the same with the new note first. The body is trimmed and cut to `max`. `400` for an empty note.
- `DELETE /:noteId?family=<email>` → `200`, the same as now. Only your own notes go (`mine`); someone else's, or one already gone, stays as it is with no error.

`400` without a family; `404` for anyone not on the team's staff.

#### `GET /teams/:teamId/reports` and `POST /teams/:teamId/reports/:reportId` (staff)

The staff Reports page, as the web's (`listReports`): what people on the team reported with `POST /reports`. Fixture: `team-reports.json` (Sam Ortega).

- `GET` → `200 { "open", "handled", "words" }`. `open` is newest first, each `{ "id", "kind", "reason", "reasonLabel", "urgent", "byline", "excerpt", "details", "createdAt", "canResolve", "reviewNote", "canRemove", "removeLabel", "dismissLabel" }`: `byline` says what and who in the web's words ("Message by Sami Haddad · reported by Dana Wells", "About Sami Haddad · …" for a person), `excerpt` is the reported text as it was (null for a person, or a post with no caption), `details` the reporter's own words, `urgent` true when a child may be at risk. When `canResolve` is false the report is about someone on the team's staff (the viewer or another), which only BenchTalk acts on: show `reviewNote` instead of buttons (null otherwise). Show the remove button only when `canRemove` (never for a person); `dismissLabel` is "Dismiss", or "Mark handled" for a person. `handled` is the last 30 closed, each `{ "id", "kind", "line", "status" ("removed" | "dismissed"), "statusLabel" }`. `words` has `intro`, `emptyTitle`, `empty`, `handled` and `removeConfirm` (ask before removing).
- `POST /:reportId { "action": "remove" | "dismiss" }` → `200`, the same as `GET` as it is now. Remove takes the message (wiped, like a sender's delete), post or comment down for everyone; either closes every open report on the same thing. `404` for a report not on this team, `403 forbidden` for one about anyone on the staff, `409 conflict` when someone already closed it (show the message and reload).

`404` for anyone not on the team's staff.

#### Roster: `/teams/:teamId/players` (staff)

The staff Roster, as the web's (`roster.server.ts`): add, edit and remove players, their photos, preferred positions and guest time. Importing a roster from a file stays on the web (decided 2026-12-18): link to `importPath`.

- `GET /players` → `200 { "players", "pastGuests", "importPath", "words" }`. `players` by name, each `{ "id", "name", "jerseyNumber", "description", "photoUrl", "positions", "guestLabel" }`: `photoUrl` absolute or null, `positions` abbreviations ("GK"), `guestLabel` "Guest until Sun, Dec 27", "Guest, last day today" or null for a regular player. `pastGuests` are guests whose last day is over, the same shape ("Guest, ended Dec 10"); their families no longer see the team. `words` has `empty` and `pastGuests`. Fixture: `team-roster.json`.
- `GET /players/new` and `GET /players/:playerId` → `200 { "player", "adult", "positionGroups", "suggestedGuestUntil", "today", "words" }`, the Add and Edit player forms. `player` is null when adding, else `{ "id", "name", "jerseyNumber", "description", "photoUrl", "positions", "guestUntil", "guestStatus" ("regular" | "guest" | "archived"), "guestLabel", "contacts" }`; `contacts` is set only on an adult team (`adult`): `{ "email", "phone", "emergencyName", "emergencyPhone", "emergencyEmail" }`, the player's own and one emergency contact, empty strings when unknown. `positionGroups` is the team format's positions, `[{ "label": "Goalkeepers", "positions": [{ "abbreviation", "name" }] }]`. `suggestedGuestUntil` starts a new guest's last day (the coming Sunday). `words` has `guest`, `lastDay`, `notes` and `positions` (hints under each field), `archived` (shown on a past guest, else null) and `endGuest` (beside End guest access now, only on a current guest, else null). Fixtures: `team-player-form-new.json`, `team-player-form.json`.
- `POST /players` `{ "name", "jerseyNumber"?, "description"?, "positions"?, "photoUrl"?, "guestUntil"?, "contacts"? }` → `201 { "player", "familyPath" }`: the new roster row, and for a youth guest the web's Edit family page for them (their family is usually invited at once; null otherwise). `jerseyNumber` 0 to 99 or null, `guestUntil` (`YYYY-MM-DD`, today or later) makes them a guest, null a regular player. Fixture: `team-player-saved.json`.
- `PUT /players/:playerId`, the same body → `200 { "player" }`. Send every field you show: `positions: []` clears them, `guestUntil: null` makes them a regular player. `photoUrl` left out keeps the photo and null removes it; `contacts` left out keeps an adult player's. A past guest's last day can stay as it was; any other last day must be today or later.
- `POST /players/:playerId/end-guest` → `200`, the Edit form as it is now: yesterday becomes a current guest's last day, so they're a past guest from today. `400` when they aren't a current guest.
- `DELETE /players/:playerId` → `204`. Their parent links, RSVPs, task checks, job spots and shares not yet invoiced go with them. `409 conflict` with the reason when they have money history or saved lineups (show the message).
- **Photos.** Make one 320px square JPEG on the phone, then `POST /players/photo { "name", "size", "type" }` → `201 { "upload": { "key", "url", "method", "field", "headers" } }`, sent the way `POST /feed/uploads` describes. The file host answers with JSON whose `ufsUrl` is the photo's address: save the player with it as `photoUrl`. Only those addresses are taken. Up to 4 MB. Fixture: `team-player-photo.json` (illustrative).

A `400` names what to fix in `error.field` (`name`, `jerseyNumber`, `positions`, `photoUrl`, `guestUntil`, or a contact field), or null. `404` for a player not on the team, or anyone not on the team's staff.

#### Families: `/teams/:teamId/families` (staff)

The web's Families and Edit family pages (`families.server.ts`, words and rules pure in `families-json.ts`): who's on the app, inviting them, their team role, one family's page, and adding or editing a household on a youth team.

- `GET /families` → `200 { "adult", "isOwner", "households", "missing", "inviteAll", "words" }`. A household is the parents and guardians of the same players: `{ "email", "name", "players", "guestLabel", "parents" }`, where `email` (the first parent's) opens the family's page and Edit family. Each parent is `{ "email", "names", "key", "status", "badge", "staffRole", "staffInvite", "invitedAt", "note", "noteTone", "invite", "inviteUrl", "role" }`: `badge` is `{ "text", "tone" }` ("On the app", "Invited", "Invite expired", "Not invited"); `staffRole` their role on the staff and `staffInvite` a coach invite they haven't accepted, each `{ "value", "label" }` or null; `note` a line under them ("Not linked yet: Ava", the expired link) or null; `invite` the button, `{ "label", "primary" }` ("Invite", "Resend", "Send new link", "Link new kids") or null; `inviteUrl` their invite link to share (a coach invite's only for the owner) or null; `role`, for the owner once they're on the app, `{ "current", "choices": [{ "value", "label" }] }`. `missing` are players nobody can be invited for yet (`{ "id", "name" }`: Add family for them). `inviteAll` is `{ "count", "label" }` while anyone is waiting for an invite, else null. `words` has `title`, `add`, `summary`, `noEmail` (null when email works), `emptyTitle`, `empty`, `missingTitle` and `missingHint`. Fixture: `team-families.json`.
- `POST /families/invite { "email" }` or `{ "all": true }` → `200 { "summary", "outcomes" }`, each outcome `{ "email", "result", "url" }`: `sent`, `link-only` (no email went out: share `url`), `linked` (already on the app, more players linked) or `no-players`. Emails families, so the app never retries it by itself; ask before Invite all. Resending a coach invite is the owner's: `403`. Fixture: `team-families-invite.json`.
- `POST /families/role { "email", "role" }` → `200 { "message" }`. The owner gives a parent on the app a staff role (`coach`, `assistant-coach`, `team-manager`) or takes it away (`parent`). `403` for anyone else.
- `GET /families/family?email=<email>` → `200`, one family's page: `{ "email", "label", "key", "parentNames" (null on an adult team), "players" ([{ "id", "name", "notLinked" }]), "badge", "reach" (how a message reaches them), "invite", "inviteUrl", "upcoming", "announcements", "notes", "words" }`. `upcoming` is the next two weeks' events with each player's answer, `{ "key", "type", "id", "title", "date", "time", "answers": [{ "playerId", "text", "tone" }] }`; `announcements` the latest four sent to them with how they took each (`badge`); `notes` is `{ "email", "count" }`, read and added with `/family-notes?family=<email>`. `key` starts your private thread with them: `POST /teams/:teamId/conversations { "keys": [key] }`. Fixture: `team-family.json`.
- `GET /families/household?email=<email>` (Edit family) or `?playerId=<id>` (Add family, that player picked) → `200 { "isNew", "isOwner", "guardians", "newGuardianRoleHints", "playerIds", "related", "roster", "roles", "suggestedGuestUntil", "today", "words" }`. Each guardian is `{ "originalEmail", "name", "email", "phone", "badge", "onApp", "role", "roleLocked", "roleHints", "needsInvite", "staffInvitePending" }`: `role` is their staff role, a pending coach invite's, or `parent`; `roleHints` says, for each choice in `roles`, what saving it does; `roleLocked` for the team's owner. `roster` is every current player `{ "id", "name", "guestUntil", "guestLabel" }` to pick from; `related` are other parents of some of these players, edited on their own. Youth teams only: `400` on an adult team, whose players are edited on the Roster. Fixtures: `team-family-household.json`, `team-family-household-new.json`.
- `POST /families/household { "guardians", "playerIds", "guests"?, "invite"? }` → `200 { "emails", "message", "invited" }`. Every guardian the form shows, `{ "originalEmail" (null or left out for a new one), "name", "email", "phone"?, "remove"?, "role"? }`; `role` counts only for the owner, and left out keeps theirs. `guests` lists `{ "playerId", "guest", "lastDay" }` for the players whose guest choice was shown; anyone left out keeps their guest days. `invite: true` is Save and invite: everyone who hasn't had a working invite yet gets one. `emails` is the household's emails after saving; `message` says what happened to roles and invites, or null. `400` with the reason to show (no one kept, an email already on the team, no player picked). Fixture: `team-family-household-saved.json`.
- `DELETE /families/household?email=<email>` → `204`: every parent and guardian of that household off the team, their pending invites cancelled. The players stay.

`404` for a family not on the team, or anyone not on the team's staff.

#### Tasks: `/teams/:teamId/tasks` (staff)

The web's Tasks pages (`staff-tasks.server.ts`, words and rules pure in `tasks-json.ts`; the task rules themselves are `tasks.core.ts`): the tasks and who has done them, one task's page, New and Edit, Message and Remind. A family's own list is `/family/tasks`.

- `GET /tasks` → `200 { "today", "adult", "toConfirm", "tasks", "families", "players", "words" }`. `tasks` are in due date order, `{ "id", "title", "details", "link", "dueDate", "due", "perFamily", "coachConfirms", "assignAll", "assigned", "done", "waiting", "open" }`, where `due` is `{ "text", "overdue" }` ("Due Dec 5") or null, and `waiting` counts families who checked it and wait for a coach. `families` groups the players who share parents: `{ "key", "label", "open", "waiting", "players", "message" }`; each player has `marks`, one per task they're on in `tasks` order, `{ "taskId", "state" (`open`, `waiting`, `done`), "confirmed", "via", "label" }`, and `message` is a Message button per parent with something open, `{ "email", "name", "onApp", "open", "button" }`. `players` is the roster (`{ "id", "name" }`), to pick who a new task is for. `toConfirm` is how many marks wait on a coach across the team. Fixture: `team-tasks.json`.
- `POST /tasks { "title", "details"?, "link"?, "dueDate"?, "perFamily"?, "coachConfirms"?, "everyone", "playerIds"? }` → `201`, the new task's page. `everyone: true` also covers players added later; otherwise `playerIds` picks. A link without a scheme gets `https://`, and only web addresses are kept. `perFamily` is ignored on an adult team.
- `GET /tasks/:taskId` → `200 { "today", "adult", "task", "summary", "scope", "perFamilyNote", "filters", "startFilter", "rows", "unassigned" }`. `filters` are the chips (`{ "value", "label", "count" }`: `confirm` only when the task needs a coach or anything waits, then `open`, `done`, `all`) and `startFilter` the one to open on. Each row is a player on it: `{ "playerId", "name", "jerseyNumber", "family" (their parents, null on an adult team), "state", "confirmed", "via", "status", "familyDone", "coachDone", "note" }`, where `familyDone` and `coachDone` are `{ "text", "at" }` ("Done by Maria Lopez", "Confirmed by Sam") or null and `status` says it in words when neither is set. `note` is staff only and never reaches a family. `unassigned` are current players not on it (`{ "id", "name" }`). Fixture: `team-task.json`.
- `PATCH /tasks/:taskId { "title", "details"?, "link"?, "dueDate"?, "perFamily"?, "coachConfirms"? }` → `200`, the page again. Send every field as the form shows it: one left out is cleared.
- `DELETE /tasks/:taskId` → `204`: the task and everyone's checkmarks. Ask first.
- `POST /tasks/:taskId/players { "change", "playerIds", "note"? }` → `200`, the page again. `change` is `confirm`, `unconfirm` (take back), `assign` (add to the task), `unassign` (take off it: a task for everyone becomes one for the players left) or `note` (the note on the one player, empty to clear it). Confirming fills in the family's side too, and taking it back clears it only when a coach had checked it. On a once per family task one player's change reaches their siblings, so show the page that comes back rather than changing one row.
- `POST /tasks/message { "email" }` → `200 { "conversationId", "draft" }`: your own private thread with that parent (made if it's new) and their open tasks written out for the box (`draft`, null when nothing's open now), to edit and send. Nothing is sent. Fixture: `team-task-message.json`.
- `GET /tasks/remind` → `200 { "families", "defaults", "from", "emailConfigured", "redirectedTo", "hint", "words" }`: the families with something still open (a task waiting on a coach doesn't count), `{ "email", "label", "onApp", "open", "summary" }`; `defaults` the subject and message to start from; `from` the address emails come from; `redirectedTo` is set outside production, where every family's email goes to you instead. Fixture: `team-tasks-remind.json`.
- `POST /tasks/remind { "subject", "body", "push", "email", "families", "test"? }` → `200 { "message", "counts" }`: each picked family gets the message in their thread with you with a card listing their open tasks, plus a push and an email as picked. `message` is the line to show ("Messaged 2 families."), `counts` is `{ "messaged", "emailed", "failed", "pushed" }`. `test: true` emails only you, as one of them would get it, and answers `200 { "tested": true }`. Emails, so the app never retries it by itself; ask before sending. `400` with the reason (nothing picked, neither push nor email, nobody still has anything open), `503` when email isn't set up and was asked for. Fixture: `team-tasks-reminded.json`.

`404` for a task not on the team, or anyone not on the team's staff. A refusal is `400` with the reason to show.

### Announcements (staff, signed in)

Every route is under `/teams/:teamId/announcements` and answers `404` to anyone not on the team's staff. Sending, Send a test, Remind and Send again all email, so each answers `503 server_error` when email isn't set up on the server (the compose form's `emailConfigured` says so first). Locally, try them against `scripts/dev/fake-resend.mjs`, never a real key.

#### `GET /teams/:teamId/announcements`

→ `200 { "announcements": [...], "webPath" }`, newest first, as the web's list: `askLabel` ("Asked for “Got it”"), `respondedLabel` ("6 of 11 responded"), `replied`, `failed`, `bounced`. Any staff member. Fixture: `team-announcements.json`.

#### `GET /teams/:teamId/announcements/new`

→ `200 { "families", "from", "hasOwnAddress", "emailConfigured", "redirectedTo", "words", "asks", "limits" }`, what the compose form needs: every family with an email on file (`email`, `label`, `onApp`), the From line, the asks with their words, and `limits.subject`/`limits.body`. `redirectedTo`, outside production, is where every family's copy goes instead (the sender's own address); show it. Fixture: `announcement-compose.json`.

#### `POST /teams/:teamId/announcements`

`{ "subject", "body", "ask": "none"|"ack"|"reply", "familyEmails": [...] }` → `201 { "id" }`. Emails each family and puts the copy in the app, as the web's Send: every family's email means the team chat (replies there are public, under it), fewer means each family's private thread with the sender. One email per family takes seconds. **Never retry it on your own**: a second call is a second announcement, so on no answer tell the person to check the list. `400` for a missing field, a word the app doesn't allow, or no family on the team among those emails.

#### `POST /teams/:teamId/announcements/test`

The same body → `200 { "sentTo" }`: the email families would get, to the sender's own inbox. Nothing is recorded. `502 server_error` when the email didn't go (`message` says why).

#### `GET /teams/:teamId/announcements/:announcementId`

→ `200` the tracker, as the web's: `announcement` (with `body`), `senderName`, `sentByMe`, `shared` (in the team chat), `summary` (`responded` of `total`, `percent`, `label`, the counts; `opened` is null until any email open is reported, `acknowledged` only when Got it was asked), `filters` with their counts and `defaultFilter`, and `recipients`. Each recipient has its `badge` (`text`, `tone`), `needsYou`/`needsYouReason`, `quiet` (hasn't done what was asked), the email's `timeline`, `lastReply`, and where it is in the app: `conversationId` (your private thread with them, or the team chat; null for someone else's private copy) and `messageId` (the team chat copy, whose replies are in the thread under it). `remind` and `retry` (`count`, `label`) are there only for the sender, when there's someone to remind or an email that didn't go. Fixture: `announcement-tracker.json`.

#### `POST /teams/:teamId/announcements/:announcementId/remind`

→ `200 { "reminded" }`. Emails a reminder to each family who hasn't done what was asked. Only the sender: `403` for anyone else (replies land in the sender's private threads).

#### `POST /teams/:teamId/announcements/:announcementId/retry`

→ `200 { "resent", "stillFailed" }`. Sends again to the families whose email didn't go out. Only the sender (`403` otherwise). Rows are claimed first, so a second call while one runs sends each family once.

### To do (signed in)

What the coaches asked the family to do (forms, fees, sign-ups), the same as the web's To do tab. Staff tasks come with the coach side.

#### `GET /family/tasks`

→ `200 { "today", "justMe", "multipleTeams", "open", "tasks": [...] }`. Fixture: `family-tasks.json` (Maria Lopez, two kids).
- `tasks` are in due date order, tasks with no due date last, and include ones already done; show `open` and `waiting` first and keep `done` behind a "Show done". Someone with no kids gets an empty list.
- Each task is `{ "id", "taskId", "teamId", "teamName", "title", "details", "link", "dueDate", "coachConfirms", "state", "confirmed", "playerIds", "kidNames" }`. A task for every family shows once per kid unless the coach made it once per family, so key rows on `id`, never `taskId`.
- `open` counts the tasks still to do (`state` `open`): the tab's badge.
- `state`: `open` (nothing yet), `waiting` (the family checked it and a coach has to confirm it; say "Waiting for the coach to confirm"), or `done`. `confirmed` means a coach checked it, and the family can't take that back: show no Undo.
- `kidNames` are first names, empty when the task is for all of the family's kids on that team. Show `teamName` only when `multipleTeams`. `justMe` (only adult teams) means say "you" rather than "your family".
- `dueDate` is `YYYY-MM-DD`, shown only while the task is open, and overdue when before `today` (the server's date, so the app agrees with the web). `details` and `link` are shown until it's done; `link` is always `http(s)`.

#### `PUT /family/tasks`

`{ "taskId", "playerIds", "done": true | false }` with a row's own `taskId` and `playerIds` → `200`, the list as `GET` returns it. `done: true` is the family's Done, `false` takes their check back (it leaves a coach's confirmation). Someone else's kids, kids on different teams or a task that's gone is `400 bad_request` with a message to show; reload the list then.

### Finances (signed in)

What the family owes the team, how to pay it, and what they've paid, the same as the web's family Finances page. Staff finances come with the coach side.

#### `GET /family/finances`

→ `200 { "multipleTeams", "methods": [...], "teams": [...] }`, one entry per team the family has kids on (an empty list with no kids). Fixture: `family-finances.json` (Maria Lopez, two kids). Every amount is whole cents in a field named `...Cents`; never do money arithmetic in floating point. Show a team's `teamName` over its section only when `multipleTeams`.
- `methods`: `{ "id", "label" }` for "I sent a payment", in order. Show `label`.
- Each team: `{ "teamId", "teamName", "owedCents", "dueBackCents", "nothingYet", "pay", "pending", "claim", "invoices", "shares", "history" }`.
  - The amount at the top: "You owe" `owedCents` when above 0; otherwise "The team owes you" `dueBackCents` when above 0 ("The coach pays it back, or it counts toward your next invoice."); otherwise "You're all paid up." `nothingYet` (no invoices, payments or history yet) says "Nothing to pay yet. When the coach sends an invoice, it shows up here." instead.
  - `pay`: `{ "note", "accounts": [{ "id", "provider": "venmo" | "zelle", "handle", "name", "label", "payUrl" }] }`. While something is owed, each Venmo account's `payUrl` opens Venmo with the amount and `note` filled in; open it as a link. Zelle has no link: show `label` (and `name`), the amount and `note` to copy, to send from the bank's app. Ask for `note` in the Venmo note or Zelle memo every time: it's how the coach's forwarded emails match the payment to the family. No accounts: "Pay the coach the way they asked (cash, check, Venmo or Zelle), then tell them below."
  - `pending`: payments they said they sent, waiting for staff: `{ "id", "amountCents", "method", "methodLabel", "createdAt" }`. "You sent $X on Zelle. Waiting for the coach to confirm it arrived.", with Cancel.
  - `claim`: null, or `{ "suggestedCents", "method" }` when "I sent a payment" is offered (something is still owed beyond what's pending): prefill the amount and method from it.
  - `invoices`, newest first: `{ "id", "number", "issuedOn", "totalCents", "paidCents", "remainingCents", "status", "label", "lines": [{ "id", "label", "amountCents", "refundableText" }], "footnote" }`. `status` is `due`, `partPaid`, `paid` or `moneyBack` (a total of 0 or less); show `label` ("Due", "$70.00 left", "Paid", "Money back"). Open ones start expanded. Show a line's `refundableText` under it and `footnote` under the lines when they're there.
  - `shares`, what each kid's share of each expense comes to: `{ "id", "itemName", "details", "kidName", "chargedCents", "remainingCents", "coveredCents", "refundedCents", "status", "label", "dueDate", "refundableText" }`. `status` is `owed`, `paid` or `covered`; show `label`. `kidName` (a first name) is only there with several kids. `dueDate` only while something is left.
  - `history`, newest first: `{ "id", "text", "memo", "kidName", "occurredOn", "amountCents" }`. `amountCents` is positive when it adds to what they owe and negative when it takes away (a payment, a refund): show those as "−$60.00" in the success colour. Reversed lines are left out. A payment never carries its memo or who paid beyond "You paid".
- Key every row on its `id`: one payment over two kids is two history rows.

#### `POST /family/finances/claims`

`{ "teamId", "amount", "method", "note", "clientKey" }` → `201`, the finances as `GET` returns them. "I sent a payment": nothing posts until staff confirm the money arrived; staff get an alert. `amount` is dollars as typed (`"85"`, `"85.50"`, `"$1,234.56"`), read without floats; `method` is a `methods` id; `note` is for the coach; past 300 characters it's cut. Make `clientKey` (8 to 100 characters) once when the form opens and send the same one on a retry, so a retry makes one claim. A bad amount is `400 bad_request` with a message to show; a team they have no kids on is `404`.

#### `DELETE /family/finances/claims/:claimId`

→ `200`, the finances again. Takes back a pending claim of their own. Someone else's claim, or one staff already handled, changes nothing.

### Feed (signed in)

The team photo and video feed (`feed.view`) and posting to it (`feed.post`). Each call answers with what to show, so the app never works out counts itself.

#### `GET /feed?before=<postId>&limit=15`

`200 { "posts", "hasMore" }`: every team the person has kids on, newest first, as the family app's Feed (a `teamId` filter for the coach side can come later without changing this). Someone with no kids gets an empty list. Page back with `before` set to the oldest post's id; `limit` is 1 to 50 (15 by default). Posts by people they blocked are left out. Fixture: `feed.json` (the demo team, with a two-photo post and a video).

Each post: `id`, `teamId`, `teamName` (only when they see more than one team, else null), `caption` (null when there's none), `createdAt`, `author: { id, name, role }` (`role` is their staff role or null), `mine`, `stats: { likes, liked, comments }`, `canDelete` (their own post, or staff), `canReport` (anyone else's), and `media`:
- `{ id, type, url, displayUrl, width, height }`, in order. `type` is `image` or `video`.
- Every address is absolute. For a photo, load `displayUrl` (a 1280px copy) and fall back to `url` (the original, which can be 32 MB) only when it's null. For a video, `displayUrl` is its poster; play `url` when tapped.
- `width` and `height` give the shape (the 1280px copy's size), or null: use them to size the picture before it loads.

#### `GET /feed/posts/:postId`

`200 { "post", "comments", "likedBy" }`: the post as above, its comments oldest first, and `likedBy` ("Jordan, Maria and 3 others", newest first) or null. `404` when it's deleted, its author is blocked, or it's on a team they aren't on. Fixture: `feed-post.json`.

Each comment: `id`, `clientId`, `body`, `createdAt`, `author: { id, name, role }`, `mine`, `canDelete` (their own, or staff), `canReport` (anyone else's).

#### `PUT /feed/posts/:postId/like`

`{ "liked": true }` → `200 { "post", "comments", "likedBy" }`. Sets the like to the value sent, so a retry can't undo it.

#### `POST /feed/posts/:postId/comments`

`{ "clientId", "body" }` → `201 { "post", "comments", "likedBy" }`. `clientId` is a UUID made once per comment and kept across retries: a retry posts once. `body` is 1 to 1,000 characters. Before someone's first comment, ask for the terms (`POST /terms`). The post's author gets a push.

#### `DELETE /feed/posts/:postId/comments/:commentId` and `DELETE /feed/posts/:postId`

A comment (`canDelete`) → `200 { "post", "comments", "likedBy" }`; one already gone is fine. The post (`canDelete`) → `204`, its files too. `403 forbidden` when it isn't theirs to delete.

Report a post or comment with `POST /reports` (`kind` `post` or `comment`), then offer to block its author.

#### Posting: `POST /feed/uploads`, then `POST /feed/posts`

A post is made the way the web makes one: each photo or video is uploaded the moment it's picked, waits as the person's draft, and **Post** turns their drafts into one post. Before someone's first post, ask for the terms (`POST /terms`).

1. **Make the smaller copies** of each picked file, as the web does: a 1280px JPEG (longest edge, quality 0.82) and a 400px JPEG (quality 0.75). For a video, both are of its first frame, which becomes the poster. Send photos as JPEG (convert HEIC), and videos as MP4 or MOV in H.264 (iOS: the photo picker's compatible encoding), which current browsers play; HEVC isn't played everywhere.
2. **`POST /feed/uploads`** `{ "teamId", "files": [{ "name", "size", "type" }] }` → `201 { "uploads": [{ "key", "url", "method", "field", "headers" }] }`, in the order asked. Fixture: `feed-uploads.json`. Ask once per picked file: the file, then its 1280px and 400px copies (photos up to 32 MB, videos up to 1 GB). `type` is the MIME type (`image/jpeg`, `video/mp4`, ...). `403 forbidden` when they aren't on that team; `400 bad_request` with words to show when a file is too big or isn't a photo or video.
3. **Send each file** to its `url`: `method` (`PUT`), multipart form data with the file in the part named `field` (`file`), and every header in `headers`. The bytes go straight to the file host, not through BenchTalk. Its answer comes once the file is saved as a draft; then show it as uploaded.
4. **`POST /feed/posts`** `{ "teamId", "caption"?, "files": [{ "key", "displayKey"?, "thumbKey"?, "width"?, "height"? }] }` → `201 { "post", "comments", "likedBy" }`, the new post as `GET /feed/posts/:postId` gives it. Up to 10 files, in the order to show; `displayKey` and `thumbKey` are the copies' keys and `width`/`height` the 1280px copy's size; leave them out for any file whose copies failed. `caption` is up to 500 characters. A retry after it went through returns the same post. `409 conflict` when a key isn't one of their drafts for that team (drafts are cleared after a day): show the message, take those files out, and let them add them again. `400 bad_request` for a word the filter refuses. The team gets the usual push.

**`POST /feed/uploads/discard`** `{ "keys" }` → `204`: files taken out before posting, or a post given up. Keys that aren't their drafts are ignored.

### Settings (signed in)

The person's own settings, the same as the web's Settings page. Team settings come with the coach side.

#### `GET /account` and `PATCH /account`

`GET` → `200 { "name", "email", "notifications": [...], "calendar": { "https", "apple", "google" } }`. Fixture: `account.json` (Sam Ortega, a coach).
- `notifications`: each kind they can get, in the web's order, as `{ "kind", "label", "detail", "locked", "push", "email" }`. Show `label` and `detail` as they are. `locked` kinds (team announcements) can't be turned off. `email` is null when that kind never comes by email; otherwise it's their email switch. Families get six kinds; anyone on a team's staff also gets the coach-only ones.
- The choices are per account, not per device: they decide what every phone and browser gets, so show them whether or not this device has push turned on.
- `calendar`: their private calendar feed. `apple` is a `webcal://` link that opens the Subscribe sheet in Calendar; `google` opens Google Calendar's add-by-URL page; `https` is the link to copy.

`PATCH { "name" }` → `200`, the same as `GET`. An empty name is `400 bad_request` with a message to show.

#### `PUT /account/notifications`

`{ "kind", "channel": "push" | "email", "on": true | false }` → `200`, the account as `GET /account` returns it. `channel` defaults to `push`. A `locked` kind, or `email` for a kind whose `email` is null, is `400 bad_request`.

#### `POST /account/calendar/reset`

→ `200`, the account with new `calendar` links. The old link stops working at once, so say that calendars subscribed to it must be added again.

#### `GET /family/household` and `POST /family/household`

Your family, as on the web's Settings: for each youth team the person has kids on, the kids and the parents and guardians who can see them. Families add another parent, send an invite again, or remove one, with no coach approval (the same rules as the web, `utils/family-household.server.ts`). Adult teams aren't listed: the player is the person signed in.

`GET` → `200 { "households": [{ "teamId", "teamName", "kids": [{ "id", "name" }], "members": [{ "email", "name", "status", "isYou", "staff" }] }] }`. Fixture: `family-household.json`. The person signed in comes first. `status` is `joined`, `invited`, `expired` or `not-invited`. Offer Send invite for `expired` and `not-invited`, and Remove for anyone but themselves, never for `staff` (on the team staff or invited to it: "Ask your coach to make changes").

`POST { "teamId", "action": "add", "name", "email" }`, `{ "teamId", "action": "invite", "email" }` or `{ "teamId", "action": "remove", "email" }` → `200 { "message", "warning", "households" }`. Show `message` as it is; `warning` is true when it saved but the invite email didn't go out. A refusal (already in the family, already on the team with other kids, removing yourself or staff) is `400 bad_request` with a message to show; a team they have no kids on is `404`.

### Push notifications (signed in)

Which kinds of notification come is account-wide (`PUT /account/notifications`). These say whether this phone gets them. Pushes carry the same `url` as the web's (`/family/messages/<id>?thread=<id>`, `/family/feed/<id>`, `/family/todo`, `/family/finances`, `/family#<event>`, or a coach page under `/dashboard/…`): open it as a screen when the app has one, otherwise on the web.

#### `PUT /push/device` and `DELETE /push/device`

`PUT { "token", "environment"? }` → `204`. Send it every time the OS hands over a token (iOS does on every launch once notifications are allowed; Android's FirebaseMessagingService `onNewToken`, and on launch), not only the first time.
- **iOS:** `token` is the APNs device token as lowercase hex. `environment` (required) is the APNs host the build's tokens work on: `sandbox` for builds Xcode installs (a development provisioning profile), `production` for TestFlight and the App Store. A token sent to the wrong host is refused by Apple and deleted.
- **Android:** `token` is the FCM registration token. `environment` can be left out (FCM has one host; it's stored as `production`). Pushes arrive as data-only FCM messages at high priority, so the app always builds the notification itself: `data` holds `title`, `body`, `url` and, when set, `tag` (a newer push with the same tag replaces the older one), all strings.
- Any other platform gets `400 bad_request`.

The token is tied to this sign-in: Sign out (`POST /auth/logout`), a password reset or an expired token stops its pushes, and signing in again sends it again. A token someone else had on this phone moves to whoever sends it.

`DELETE { "token" }` → `204`, when the person turns notifications off in the app.

#### `POST /push/test`

→ `200 { "sent", "failed": [{ "status", "reason" }] }`, after one notification to this phone only, titled "BenchTalk", saying "Notifications work on this phone." `reason` is Apple's (`BadDeviceToken`, `Unregistered`, …) or Google's (`UNREGISTERED`, `SENDER_ID_MISMATCH`, …). `409 conflict` when this phone hasn't sent a token; `503` when the server has no key for this platform, APNs for iOS or FCM for Android (a preview deploy). Fixture: `push-test.json`.

### Invites

A family's invite link is `https://www.benchtalk.app/join/<code>`. With the iPhone app installed it opens the app (a Universal Link: the association file at `/.well-known/apple-app-site-association` claims `/join/*`, from `app/utils/universal-links.ts`); without it, the web's `/join` page. Feature `auth.join-invite`.

#### `GET /invites/:code` (no sign-in)

→ `200 { "invite": { "state", "team": { "name", "kind" }, "coachName", "kids", "email" } }`. `state` is `pending`, `accepted`, `expired` or `revoked` (a newer invite replaced it); decode unknown values leniently. `kids` are full names. `email` is where the invite went: signed out, send the sign-in code there (`POST /auth/email-code`), which links the kids by email as it signs in. `kind` `adult` means the player joins as themselves. Unknown code: `404 not_found`. It shows what the web's `/join` page shows, no more. Fixture: `invite.json`.

#### `POST /invites/:code/accept` (signed in)

→ `200 { "team": { "name" }, "linked" }`, then reload `/me`. `linked` counts kids newly linked (0 when signing in with the code already linked them). An invite code never signs anyone in. A youth team's kids join whoever is signed in; an adult team's invite only the invited email (`403 forbidden` otherwise: sign out, then sign in with that email). Used, expired or replaced: `409 conflict` (`GET` says which). Fixture: `invite-accepted.json`.

### What the stores require (signed in)

Apple and Google reject an app without account deletion, report and block, and terms agreed before posting. The full list is `docs/store-requirements.md`; `storeBlockers()` in the catalog lists what a platform still lacks.

#### `GET /account/delete` and `POST /account/delete`

`GET` → `200 { "teams": [{ "name", "nextOwner", "archived" }] }` for the confirm screen. It lists each team they own, which passes to `nextOwner`, or is archived when `nextOwner` is null. Fixture: `account-delete-plan.json`.

`POST { "confirm": true }` → `204`. It happens at once and can't be undone:
- every device is signed out, this one included; go back to Sign in;
- their feed posts, comments and likes are deleted;
- messages stay, from "Deleted account".

Put it in account settings, with one confirmation step and no more.

#### `POST /reports`

`{ "kind": "message" | "post" | "comment" | "user", "targetId", "reason", "details"?, "teamId"? }` → `201 { "id" }`. Fixture: `report-created.json`.
- `reason`: one of `harassment`, `inappropriate`, `spam`, `safety` or `other`. The labels are in `REPORT_REASON_LABELS` (`app/utils/moderation.ts`).
- `teamId` is for reporting a person: the team you're both on.
- Returns `404 not_found` if the reporter can't see the target, or is reporting themselves.

The team's staff and BenchTalk are told. After a report, offer to block the person.

#### `GET /blocks` and `POST /blocks`

`GET` → `{ "blocked": [{ "id", "name", "blockedAt" }] }`, for a Blocked people list in Settings. Fixture: `blocks.json`.

`POST { "userId", "blocked": true | false }` → `204`. The blocker stops seeing that person's messages, posts and comments, and stops getting pushes from them. Nothing tells the blocked person. Neither can start a new private thread or group with the other.

#### `POST /terms`

`{ "version": "2026-12-07" }` → `204`. `/me` has `terms: { version, accepted }`. Before someone's first post, if `accepted` is false, show the terms (`links.terms`) and an Agree button that posts `terms.version`. A stale version gets `400 bad_request`: reload `/me` and ask again.

#### Posting

Every endpoint that posts text refuses slurs and sexually explicit words with `400`, with a `message` to show as is. That covers messages (`POST /conversations/:id/messages`) and feed comments (`POST /feed/posts/:postId/comments`), and captions once posting comes to the API.

### The coach side (signed in, staff)

Every coach route is `/teams/:teamId/...`, with the team's id from `/me`'s `staff`. It answers `404 not_found` for anyone not on that team's staff (the owner or an active staff member), families included, and for an id that isn't a team, so the answer never says whether a team exists.

#### `GET /teams/:teamId/home`

→ `200 { "team", "words", "today", "nextGame", "laterGames", "hasPastGames", "comingUp", "roster", "needsYou" }`: the team's Home, as the web's overview shows it. Fixture: `team-home.json`.
- `team` is `{ "id", "code", "name", "kind" }`; `words` has `family` and `families` for the team's kind ("player" and "players" on an adult team).
- `nextGame` (or null) is the first game not over yet (a game today stays next until it ends, as in `/family/schedule`'s `nextGameKey`): `{ "id", "opponent", "date", "time", "field", "homeAway", "arriveBy", "lineup", "plannedQuarters", "rsvps" }`. `arriveBy` is `HH:MM` or null; `lineup` is "Ready", "Not started" or "2 of 4 quarters", `plannedQuarters` which quarters have players on the field, `rsvps` `{ "yes", "no", "maybe", "none" }`. `opponent` can be null. `laterGames` are the next few after it, without those three.
- `comingUp` is the next two weeks of games and practices (not cancelled, not over, the next game left out), each `{ "key", "type", "id", "title", "date", "time", "endTime", "location", "arriveBy", "rsvps" }`.
- `roster` is the current players, `{ "id", "name", "jerseyNumber" }`.
- `needsYou` is what's waiting on this staff member, in order, each `{ "key", "kind", "title", "detail", "id", "webPath" }`. `kind` is `unread` (a family thread or group with unread messages; `id` is the conversation), `moreUnread`, `announcement` (asked for something and hasn't heard from everyone; `id` is the announcement), `unmatched` (emails to sort), `invite` (families not on the app) or `missingEmail`; show an unknown kind with its title. `webPath` opens the same thing on the web, for what the app doesn't have yet.

#### `GET /teams/:teamId/schedule`

→ `200 { "today", "upcoming", "past", "webPaths" }`: the staff Schedule, as the web's Schedule page shows it. Fixture: `team-schedule.json`.
- `upcoming` is in order, each item `{ "kind": "event", "event" }` or `{ "kind": "tournament", "tournament" }`; skip an unknown kind. A tournament sits above its first day's games, or at the top once it's under way, and is `{ "id", "name", "startDate", "endDate", "location", "games", "webPath" }`.
- An `event` is a game or practice from today on: `{ "key", "type", "id", "date", "time", "endTime", "title", "location", "homeAway", "arriveBy", "cancelled", "weekly", "familyNotes", "coachNotes", "tournament", "rsvps", "jobs", "expenses", "webPath", "editPath", "lineupPath" }`. `coachNotes` are the coach's own (staff only); `familyNotes` are what families see. `rsvps` is `{ "yes", "no", "maybe", "none" }`, null when cancelled. `jobs` are `{ "id", "title", "holders" (labels), "openSpots" }`; `expenses` (games) `{ "itemId", "name", "cents" }`. `webPath` is the event page on the web; `editPath` and `lineupPath` (games) open those on the web.
- `past` is games before today, the most recent first: `{ "key", "id", "date", "time", "title", "location", "homeAway", "coachNotes", "lineupPath" }`.
- `webPaths` has `addGame`, `addPractice`, `addTournament` and `jobsByFamily`, for what the app doesn't have yet. Apps from 0.19.0 add and edit through the routes below instead.

#### The event page: `/teams/:teamId/events/:eventType/:eventId`

`eventType` is `game` or `practice`. Every route here answers `404 not_found` when the event isn't on the team's schedule, and the ones that change something answer with the event page as it is now (the `GET` shape), so the app redraws from one response.

- `GET` → `200 { "today", "event", "canAnswer", "canRemindJobs", "rsvps", "players", "jobs", "assignable", "webPath" }`. Fixture: `team-event.json`.
  - `event` is `{ "key", "type", "id", "date", "time", "endTime", "title", "location", "homeAway", "arriveBy", "cancelled", "notes", "tournament" }` (`notes` are what families see).
  - `canAnswer` (answering for a family, Remind) and `canRemindJobs` are false once the event is past or cancelled. Jobs can still be changed then, so the season's record stays right.
  - `players` are the players on the team that day (a guest only up to their last day): Going, then Maybe, then Can't go, then no reply, each `{ "id", "name", "jerseyNumber", "status" (null = no reply), "answeredBy" (a name or null), "onApp" }`.
  - `jobs` are `{ "id", "title", "details", "timing", "mode", "spots", "openSpots", "holders" }`, each holder `{ "signupId", "kind" ("family" or "staff"), "label" }`.
  - `assignable` is who a job can be given to: families on the team that day, then staff, each `{ "key", "kind", "label" }`.
- `PUT .../rsvps { "playerId", "status" }` → `200`: staff answering for a family (`yes`, `maybe`, `no`). `400` for a player not on the team that day.
- `POST .../jobs { "title", "details"?, "timing"?, "mode"?, "spots"? }` → `201`. `timing` is `before`, `during` or `after`; `mode` `volunteer` (families take spots, the default) or `assigned` (staff put people on); `spots` 1 to 20, default 1. `400` with the web form's message otherwise.
- `PATCH .../jobs/:jobId` with the same fields (the whole job) → `200`; `DELETE .../jobs/:jobId` → `200`, the job and its spots gone.
- `POST .../jobs/:jobId/holders { "who" }` → `201`: `who` is a key from `assignable`. A family put on an upcoming job gets a push. `409 conflict` when it's full or they're already on it.
- `DELETE .../jobs/:jobId/holders/:signupId` → `200`: takes anyone off.
- `POST .../jobs/:jobId/reminders { "to": "holders" | "volunteers" }` → `200 { "message", ...the event page }`: pushes the people on the job, or asks families to take the open spots. App pushes only, so families not on the app aren't reached; `message` says how many were. `400` once the event is over or cancelled.
- `GET .../remind` → `200 { "open", "families", "unreachable", "subject", "body", "emailConfigured", "testMode" }`: Remind who hasn't answered. Fixture: `team-event-remind.json`. `families` are the ones with a player still waiting, `{ "key", "label", "waitingNames", "onApp" }`; `key` is the family's email (staff see it on the web too). `unreachable` names waiting players with no contact email. `subject` and `body` are the suggested words. `testMode`: outside production the email goes to the sender instead.
- `POST .../remind { "subject", "body", "push", "email", "families": [key] }` → `200 { "messaged", "failed", "message" }` (fixture `team-event-reminded.json`): each family gets the message in its private thread with the sender, plus a push and/or an email. `400` when the event is over or cancelled, nothing is picked, email is picked but not set up, or none of those families is still waiting.

#### Adding and editing: `/teams/:teamId/games`, `/practices`, `/tournaments`

The web's Schedule game, Add practice and Add tournament forms and their edit pages, with the same rules (`utils/schedule-forms.ts`, `utils/schedule-edit.server.ts`). Each form's `GET` gives what it starts with and its choices; a refusal is `400 bad_request` with the web form's message to show. Dates are `YYYY-MM-DD` and times `HH:MM` (24 hour), both local to the team, never converted to a time zone. `arriveMinutes` is the event's own choice: null (or left out) follows the team's default, `0` is no arrival time, else minutes early; send back what the form had unless staff changed it, so an event that follows the default keeps following it. A `PATCH` sends the whole form, like the web's Save.

- `GET /games/new?tournament=<id>` → `200` the game form (fixture `team-game-form-new.json`): `{ "id": null, "values", "cancelled", "arriveOptions", "tournaments", "notify", "limits" }`. `values` is `{ "opponent", "date", "time", "homeAway", "field", "familyNotes", "coachNotes", "arriveMinutes", "tournamentId" }`; from a tournament's page, `tournament` starts the form in it and on its first day (only one not over yet). `arriveOptions` are `{ "minutes", "label" }`, the team default first. `tournaments` (`{ "id", "name", "startDate", "endDate", "dates" }`) are the team's tournaments not over yet, plus the one the game is in; leave the picker off when it's empty.
- `POST /games { "opponent", "date", "time"?, "homeAway", "field"?, "familyNotes"?, "coachNotes"?, "arriveMinutes"?, "tournamentId"? }` → `201 { "id" }`. `homeAway` is `home` or `away`. Families on the app get a push. A game in a tournament must be on its days.
- `GET /games/:gameId` → `200` the game form with its values (fixture `team-game-form.json`). `notify` is `{ "hint" }` (the line under "Notify families about this change"), null for a cancelled game. `coachNotes` are staff only.
- `PATCH /games/:gameId { ...the same fields, "notifyFamilies"? }` → `200` the game form. The lineup planner's formations stay. With `notifyFamilies`, families get a push naming what changed, and the change is posted in the team chat with the event card; without it nobody hears. Games aren't deleted.
- `GET /practices/new` → `200` the practice form (fixture `team-practice-form-new.json`): `{ "id": null, "values", "series", "cancelled", "weekly", "laterInSeries", "arriveOptions", "notify", "statusChange", "limits" }`. `values` is `{ "date", "startTime", "endTime", "location", "notes", "arriveMinutes" }`; `series` is what a new one starts as, `{ "repeat": "weekly", "weekdays", "endDate", "max" }` (weekdays `0` = Sunday).
- `POST /practices { "repeat": "once" | "weekly", "startDate", "endDate"?, "weekdays"?, "startTime"?, "endTime"?, "location"?, "notes"?, "arriveMinutes"? }` → `201 { "ids", "count" }`: one practice, or one on each weekday picked from `startDate` through `endDate` (at most `max`). Families on the app get a push.
- `GET /practices/:practiceId` → `200` the practice form with its values (fixture `team-practice-form.json`). `weekly` says it's in a series; `laterInSeries` is how many later practices in it there are (0: don't offer the series choices). `statusChange` is the Cancel (or, when `cancelled`, Restore) sheet: `{ "to", "title", "body", "notifyByDefault", "hint", "summary" }`, the words to start from.
- `PATCH /practices/:practiceId { "date", "startTime"?, "endTime"?, "location"?, "notes"?, "arriveMinutes"?, "applyToSeries"?, "notifyFamilies"? }` → `200` the practice form. `date` moves only this one; `applyToSeries` gives the later ones in its series the same time, arrival, place and notes. `notifyFamilies` as for games (a whole series reaches regular families only), never for a cancelled practice.
- `POST /practices/:practiceId/status { "status": "cancelled" | "scheduled", "notify", "title"?, "body"? }` → `200` the practice form. A cancelled practice stays on the schedule, crossed out. With `notify`, families get the title and message as a push and the message in the team chat with the event card; both are needed then (`limits.noticeTitle`, `limits.noticeBody`).
- `DELETE /practices/:practiceId?andLater=1` → `200 { "deleted" }`: quietly, with its RSVPs and jobs; `andLater=1` takes the later ones in its series too.
- `POST /tournaments { "name", "startDate", "endDate"?, "location"?, "notes"? }` → `201 { "id" }`: up to 14 days; nobody is notified. Its games are added with `POST /games` and its `tournamentId`.
- `GET /tournaments/:tournamentId` → `200 { "tournament", "games", "files", "limits", "webPath" }` (fixture `team-tournament.json`). `tournament` is `{ "id", "name", "startDate", "endDate", "dates", "location", "notes" }` (`notes` are what families see); `games` are `{ "id", "title", "opponent", "date", "time", "location", "cancelled" }`, each opening the event page. `files` is how many files are attached; they're on the web page (`webPath`) for now.
- `PATCH /tournaments/:tournamentId` with the same fields → `200 { "note", ...the page }`: `note` says when games left it because they aren't on its days any more. `DELETE` → `200 { "deleted": true }`: its games stay on the schedule, ungrouped, and its files go.


#### The lineup planner: `/teams/:teamId/games/:gameId/lineup`

The web's lineup planner, quarter by quarter, with the same writes (`utils/lineup-edit.server.ts`); the rules are in `utils/lineup-json.ts`. `404 not_found` when the game isn't this team's.

- `GET` → `200 { "game", "format", "formations", "progress", "players", "quarters", "shareUrl", "webPath" }`. Fixture: `team-lineup.json`.
  - `game` is `{ "id", "title", "opponent", "date", "time", "field", "homeAway", "cancelled" }`.
  - `formations` are the team format's, in order, each `{ "index", "key", "name", "positions" }`; a position is `{ "number", "x", "y", "abbreviation" }`, with `x` and `y` from 0 to 100 across and down the field (the goal is at the bottom).
  - `progress` is "Ready", "Not started" or "2 of 4 quarters" (quarters with anyone on the field), as Home shows it.
  - `players` are the players on the team that day (a guest only up to their last day), by name: `{ "id", "name", "jerseyNumber", "photoUrl", "positions" (their preferred abbreviations), "quartersOn", "quartersBench", "quartersOut" }`.
  - `quarters` are always four, each `{ "quarter", "formation" (an index into `formations`), "field", "bench", "out", "changes" }`. `field` is `[{ "position", "playerId" }]` by position number, only the positions filled; `bench` is player ids sitting out; `out` is `[{ "playerId", "reason" }]` with `reason` `absent` or `injured`. A player in none of them is still to place. `changes` (null for the first quarter) is what changes going into it: `comingOn` `[{ "playerId", "position" }]`, `goingOff` `[{ "playerId", "position" }]` (the position they leave) and `moving` `[{ "playerId", "from", "to" }]`; anyone not on the field counts as off it.
  - `shareUrl` is the public link for families while one is live (24 hours), else null. `webPath` opens the planner on the web, for the AI assistant and Game day.
- `POST { "action", ... }` → `200` the planner as it is now. `400 bad_request` with a message to show for an edit that can't be made; `404` for a player not on the team that day.
  - `{ "action": "assign", "quarter", "playerId", "position" }`: puts the player on a position of that quarter's formation. A player moving from another position swaps with whoever held it; from the bench or still to place, whoever held it becomes still to place. A player out that quarter comes back.
  - `{ "action": "bench", "quarter", "playerId" }` sits them out; `{ "action": "unplace", "quarter", "playerId" }` takes them off the field or bench, back to still to place.
  - `{ "action": "out", "quarters": [1, 2], "playerId", "reason": "absent" | "injured" }`; `{ "action": "back", "quarter", "playerId" }` brings them back for one quarter, still to place.
  - `{ "action": "formation", "quarter", "formation" }` (an index). Players stay on their position numbers; one whose number the new formation doesn't have drops off the field until the formation changes back.
  - `{ "action": "copy", "from", "to" }`: the `to` quarter takes the other's formation, field and bench; anyone out in `to` stays out.
  - `{ "action": "clear" }` empties the field and bench in every quarter; absences and formations stay.
  - `{ "action": "share" }` makes a new 24-hour public link (any older one stops working) and answers with it in `shareUrl`.

#### Finances: `/teams/:teamId/finances` and `/teams/:teamId/finances/:memberType/:memberId`

The web's Finances tab and one person's money page (`finances.overview`, `finances.record-payment`), reading and writing the books through the same code (`utils/finances-staff.server.ts`); the JSON and its sentences are in `utils/finances-staff-json.ts`. Every amount is whole cents, named `...Cents`. Expenses have their own routes (below, from iOS 1.1.0); invoices and payment accounts open on the web for now (`webPath` plus `/invoices`, `/accounts/<id>`).

- `GET /finances` → `200 { "today", "words", "summary", "received", "claims", "families", "toInvoice", "expenses", "people", "activity", "payAccounts", "methods", "webPath" }`. Fixture: `team-finances.json`.
  - `summary` is the four totals in order, each `{ "id", "label", "cents", "hint" }`: team balance, owed to the team (with shares not invoiced yet), owed to staff, due back to families.
  - `received` are Venmo and Zelle payments that arrived by email, waiting for Record it: `{ "id", "provider", "providerLabel", "payerName", "amountCents", "note", "paidOn", "warnings", "familyKey", "matchHint", "unmatchedHint", "alsoConfirms" }`. `familyKey` is who it was matched to (null when nothing matched, or they've left), `matchHint` says how; `warnings` are sentences to show above it (not proven to be from Venmo or the bank, or a payment like it already recorded by hand).
  - `claims` are families' "I sent a payment": `{ "id", "from", "forNames", "amountCents", "method", "methodLabel", "note", "createdAt", "receiptNote" }`, where `receiptNote` says why no receipt can go out, or is null.
  - `families` are who a received payment can be recorded for, families first, then staff: `{ "key", "name", "staff", "receiptNote" }`.
  - `toInvoice` is `{ "families", "totalCents" }` while shares wait to be invoiced, else null.
  - `expenses`: `{ "id", "name", "category", "dueDate", "refundable", "settled", "totalCents", "collectedCents", "stillOwedCents", "paidOutCents", "notInvoicedCents" }`.
  - `people`: every player's family and staff member on the team or with a balance, `{ "type" (player | staff), "id", "name", "detail", "balanceCents" (owes > 0, owed < 0, counting shares not invoiced yet), "notInvoiced" }`.
  - `activity`: the newest 30 entries, `{ "id", "text", "memo", "occurredOn", "by", "amountCents", "reversed", "canUndo", "receipt" }`; `receipt` is `{ "lastAt", "count" }` on a family payment that can have its receipt sent (again), else null.
  - `payAccounts`: `{ "id", "provider", "providerLabel", "label", "name", "status" }`. `methods` are the payment methods, `{ "id", "label" }`.
- `POST /finances { "action", ... }` → `200 { "message", "warn", "finances" }`: a sentence to show (a receipt sent, or `warn` with why one wasn't) and the tab as it is now. The field names are the web form's; amounts are dollars as typed (`"85.50"`), and `clientKey` (one per form) makes a retry post once. `400 bad_request` with a message to show.
  - `{ "action": "recordReceived", "paymentId", "familyKey" }` records it and always emails the family a receipt; `{ "action": "dismissReceived", "paymentId" }`: not a team payment.
  - `{ "action": "confirmClaim", "claimId", "cents", "method", "occurredOn", "receipt", "clientKey" }`: what actually arrived; `{ "action": "dismissClaim", "claimId" }`: it never arrived.
  - `{ "action": "reverse", "txnId", "clientKey" }` (Undo, where `canUndo`); `{ "action": "sendReceipt", "txnId" }`.
- `GET /finances/:memberType/:memberId` (`player` or `staff`) → `200 { "today", "type", "id", "name", "detail", "about", "balanceCents", "owedCents", "dueBackCents", "shares", "credit", "history", "payment", "payBack", "invoices", "codes", "methods", "webPath" }`. Fixture: `team-finances-member.json`. `404 not_found` for someone not on the team's books.
  - `shares`: what each expense share comes to, `{ "expenseId", "name", "invoicedCents", "coveredOrBackCents", "paidCents", "leftCents" }`; `credit` is a sentence about credit not used up, or null.
  - `history`: newest first, `{ "txnId", "text", "memo", "occurredOn", "amountCents" (adds to what they owe > 0, takes away < 0), "reversed", "canUndo", "receipt" }`.
  - `payment` sets up Record a payment: `{ "title", "suggestedCents", "siblings": [{ "key", "name", "owedCents", "ticked" }], "receipt": { "possible", "note" } | null }` (null for staff). `payBack` is `{ "title", "hint", "suggestedCents", "memoLabel" }` while they're owed money, else null.
  - `invoices` (null for staff): `{ "familyName", "notInvoiced": { "totalCents", "lines": [{ "label", "who", "cents" }] } | null, "sent": [{ "id", "number", "issuedOn", "totalCents", "status", "payUrl" }] }`. `payUrl` is the family's no-sign-in page, for staff to copy.
  - `codes`: the Venmo note codes their parents' payments carry, `{ "name", "code" }`.
- `POST /finances/:memberType/:memberId { "action", ... }` → `200 { "message", "warn", "page" }`.
  - `{ "action": "payment", "cents", "method", "occurredOn", "sibling": ["player:<id>"], "payerName", "memo", "receipt", "clientKey" }`: for them and the siblings listed, paying each one's balance in turn.
  - `{ "action": "payBack", "cents", "method", "occurredOn", "memo", "clientKey" }`: never more than they're owed.
  - `{ "action": "reverse", "txnId", "clientKey" }`; `{ "action": "sendReceipt", "txnId" }`.
  - `{ "action": "sendFamily", "clientKey" }`: just their family's invoice, with everything in `invoices.notInvoiced` (iOS 1.1.0, `finances.invoices`). The same `clientKey` never sends twice; nothing new to invoice is a 400.
  - `{ "action": "resendInvoice", "invoiceId" }`: emails one of `invoices.sent` to the family again, as it was.

#### Expenses: `/teams/:teamId/finances/expenses` and `/teams/:teamId/finances/expenses/:itemId`

New expense and one expense's page (`finances.expenses`), through the web's code (`utils/finances-expense.server.ts`); the JSON and its sentences are in `utils/finances-expense-json.ts`. Words like `family` follow the team's kind. Amounts sent are dollars as typed (`"85.50"`), field names are the web form's, and a refusal is `400 bad_request` with a message to show.

- `GET /finances/expenses` → `200 { "today", "intro", "detailsLabel", "categories", "defaultCategory", "members", "games", "gamesHint", "webPath" }`: what New expense offers. Fixture: `team-finances-expense-new.json`. `members` are who can share it, `{ "key" ("player:<id>" | "staff:<id>"), "name", "detail", "guest", "ticked" }` (regular players start ticked); `games` are games from today on, `{ "id", "opponent", "gameDate" }`; `categories` are `{ "id", "label" }`.
- `POST /finances/expenses { "name", "category", "dueDate", "details", "refundable", "refundableCents", "mode" ("split" | "fixed"), "total", "rounding" ("dollar" | "cent"), "share": [key], "weight:<key>" (2 full, 1 half), "amount:<key>" (fixed only), "gameId": [...] }` → `201 { "id", "page" }`, `page` as below. `refundableCents` empty means all of it can come back. Sending the same name twice within 30 seconds returns the first one.
- `GET /finances/expenses/:itemId` → `200 { ... }`, `404 not_found` when it isn't the team's. Fixture: `team-finances-expense.json`.
  - About it: `id`, `name`, `category`, `categoryLabel`, `details`, `dueDate`, `refundable`, `refundableCents`, `pricing` ("$1,100.00 split, rounded up", "Each person's own amount" or null), `settled`.
  - `settledNote`: `{ "text", "hint", "canReopen" }` once settled, else null. `matchTotal`: `{ "title", "hint", "button" }` while the real cost of a split expense isn't its total and nothing's invoiced (send `matchTotal`), else null.
  - `figures`: four `{ "id", "label", "cents", "sub" }`: shares (real cost once settled), collected, still owed, paid out.
  - `people`: `{ "type", "id", "name", "detail", "half", "shareCents" (null for an expense from before shares), "invoicedCents", "nextInvoiceCents" (up or down on their next invoice), "coveredCents", "refundedCents", "paidCents", "leftCents" }`. Each opens `/finances/:type/:id`.
  - `history`: newest first, `{ "txnId", "text", "memo", "occurredOn", "by", "amountCents", "reversed", "canUndo" }`.
  - `settle` (split, not settled; else null): `{ "ready": false, "message" }`, or `{ "ready": true, "cost", "rows": [{ "key", "name", "finalCents", "change", "back" }], "outcome", "confirmPaidOut" }`. When `confirmPaidOut` is a sentence, show it as a box to tick and send `confirmPaidOut: true` with `settle`.
  - `shares` (not settled; else null): `{ "mode", "totalCents", "rounding", "unitCents", "hint", "note", "options": [{ "key", "name", "detail", "guest", "ticked", "half", "fixedCents" }], "cantGo": { "games", "keys" } | null }`. A split's share is `unitCents` (fixed since the first invoice) or the total times 2 over the weights picked, rounded the expense's way, then times the weight over 2 (`shareTargets` in `ledger.ts`). Match RSVPs unticks the regular players in `cantGo.keys` and ticks the rest; Everyone leaves guests as they are.
  - `payOut`: `{ "hint", "suggestedCents", "paidFrom": [{ "id" ("cash" | "staff:<id>"), "label" }] }`. `contribute` (split only): `{ "hint", "suggestedCents", "from": [{ "id", "label", "newMoney" }] }`; `payerName` and `method` are for new money. `refundReceived` (refundable): `{ "hint" }`. `refundFamilies` (refundable, not settled): `{ "title", "memoLabel", "options": [{ "key", "name", "invoicedCents" }] }`.
  - `files`: receipts kept with it, `{ "id", "name", "url", "isImage" }` (uploading stays on the web). `games`: every game, `{ "id", "opponent", "gameDate", "linked" }`.
  - `edit`: `{ "detailsLabel", "totalEditable", "totalCents", "roundUp", "totalLocked" }`. `categories` and `methods` are `{ "id", "label" }`.
- `POST /finances/expenses/:itemId { "action", ... }` → `200 { "page" }`:
  - `edit { name, category, dueDate, details, refundable, refundableCents, total, rounding }` (`total` and `rounding` only while `edit.totalEditable`)
  - `shares { share: [key], "weight:<key>", "amount:<key>" }`; `games { gameId: [...] }`
  - `settle { confirmPaidOut }`, `reopen`, `matchTotal`
  - `expense { cents, feeCents, paidBy, method, occurredOn, memo, clientKey }` (Pay out); `vendorRefund { cents, method, occurredOn, memo, clientKey }` (Refund received)
  - `contribute { cents, from, payerName, method, occurredOn, memo, clientKey }` (Cover part of the cost)
  - `credit { member: [key], mode ("split": this total in proportion to each share | "each"), cents, memo, clientKey }` (Refund families)
  - `reverse { txnId, clientKey }` (Undo, where `canUndo`); `deleteFile { fileId }`

#### Invoices: `/teams/:teamId/finances/invoices`

The Invoices page (`finances.invoices`), through the web's code (`utils/finances-invoices.server.ts`); the JSON, its sentences and the email previews are in `utils/finances-invoices-json.ts`. A refusal is `400 bad_request` with a message to show.

- `GET /finances/invoices` → `200 { "intro", "nextNumber", "totalCents", "drafts", "emptyText", "sendNote", "sent", "invoiceEmail", "receiptEmail", "webPath" }`. Fixture: `team-finances-invoices.json`.
  - `drafts`: what Send would send now, one per family (or staff member), `{ "key", "name", "totalCents", "lines": [{ "label", "cents", "refundable" }], "footnote", "to", "noEmail", "emailed" }`. `refundable` is "$40.00 refundable*" or null, `footnote` the line that explains it. `to` says where it goes ("To …", no email on file, or staff, who only see it in the app); every draft starts picked.
  - `sent`: newest first, `{ "id", "number", "name", "issuedOn", "totalCents", "status" ("due", "paid", "$20.00 left", "money back"), "tone" ("success" | "warning" | "neutral"), "lines", "footnote", "payUrl" }`.
  - `invoiceEmail` and `receiptEmail`: `{ "subject", "body", "defaultSubject", "defaultBody", "subjectMax", "bodyMax", "placeholders": [{ "key", "label", "hint", "token" }], "intro", "insertHint", "previewFor": [{ "key", "name" }] }`. Insert puts `token` (`{family}`) where the cursor is.
- `POST /finances/invoices { "action", ... }` → `200 { "page" }`:
  - `send { family: [key], sendKey }`: invoices the families picked with the saved email, emails and notifies them. Make `sendKey` once per screen: the same key again sends nothing more.
  - `saveEmail { subject, body }`, `saveReceiptEmail { subject, body }`: both empty put the default back.
  - `preview { email ("invoice" | "receipt"), subject, body, family? }` → `200 { "preview": { "for", "to", "subject", "text", "html" } }`: the email as it would go out from words not saved yet, for that family (the first one when left out, a sample when there's none) or the team's latest payment. Nothing is stored.

#### Team settings: `/teams/:teamId/settings`

A team's Settings (`settings.team`, `settings.staff`), through the web's code (`utils/team-settings.server.ts`); the JSON and its sentences are in `utils/team-settings-json.ts`.

- `GET /settings` → `200 { "isOwner", "details", "arrival", "kind", "staff", "invites", "invite", "archive", "webPath" }`. Fixture: `team-settings.json`.
  - `details`: `{ "name", "ageGroup", "ageGroupLabel" ("Age group" | "Division"), "season", "region", "teamNumber", "league" (false on adult teams: no region or team number), "format", "hint", "placeholders" }`.
  - `arrival`: `{ "gameMinutes", "practiceMinutes" (null = no arrival time), "choices": [{ "minutes", "label" }] (the first is null, "No arrival time"), "intro", "hint" }`.
  - `kind`: `{ "current" ("youth" | "adult"), "choices": [{ "id", "label", "hint" }], "canChange", "note" }`. Only the owner changes it, and only while the team has no players.
  - `staff`: `{ "intro", "members": [{ "userId", "name", "email" (null when the name is the email), "role", "roleLabel", "isOwner", "isMe", "canChange" }], "ownerNote", "roles": [{ "id", "label" }] }`.
  - `invites` (the owner's pending staff invites; empty for anyone else): `[{ "id", "email", "role", "roleLabel", "url", "expires" }]`. `invite` is `{ "intro", "emailConfigured" }` for the owner, else null.
  - `archive`: `{ "archived", "title", "text", "canChange", "note" }`.
- `POST /settings { "action", ... }` → `200 { "page", "message" }`, with the web form's field names. A refusal is `400 bad_request`, or `403 forbidden` when only the owner can do it, with a message to show.
  - Any staff member: `updateTeam { name, ageGroup, season, region, teamNumber }` (region and team number are left as they are on adult teams); `arriveDefaults { gameArriveMinutes, practiceArriveMinutes }` (minutes, or null for none).
  - The owner: `setKind { kind }`; `invite { email, role }` → also `"invite": { "email", "url", "emailed", "message" }` (share `url` yourself when `emailed` is false); `revokeInvite { inviteId }`; `setRole { userId, role }`; `removeMember { userId }`; `archive`; `unarchive`.

## Tokens

- `bt1_` plus 43 URL-safe characters. Keep it in the Keychain (iOS) or the Keystore (Android), never in user defaults or logs.
- One token per device sign-in. It expires 90 days after its last use (`expiresAt` moves forward as it's used), and Sign out revokes it.
- The server keeps the platform, app version and build each device last called with. That shows who is still on an old app before a version is retired.

## Rules for both sides

**Apps**
- Decode leniently: ignore fields you don't know, and map an enum value you don't know to an `unknown` case instead of failing the whole response. The server adds fields within v1 without warning.
- Send `BenchTalk-Client` from the very first build. An app that never sent it can't be told to update.
- Handle `426` everywhere, not only on `/config`.

**Server, within v1**
- Additive only: new endpoints, new optional request fields, new response fields, new enum values (apps map them to `unknown`).
- Never remove or rename a field, change its type or meaning, make an optional request field required, or change a status code. Any of these makes `/api/v2`, served beside v1.
- Retiring v1: stop shipping app builds that call it, raise `minSupported` past the last build that does (so those apps show the update screen), and remove v1 once `api_sessions` shows no recent calls on `api_version = 1`.

## Feature switches

- A feature is `true` in `/config` when its status for that platform in `app/utils/features.ts` is `beta` or `live` and the app version is at least its `since`.
- `NATIVE_FEATURES_OFF` (a Vercel env var, comma separated) turns features off without an app release: `messages.groups` for every platform, `ios:messages.groups` for one. Changing an env var on Vercel needs a redeploy of the server, not of the app.

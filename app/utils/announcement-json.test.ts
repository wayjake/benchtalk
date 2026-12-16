import { test } from "node:test";
import assert from "node:assert/strict";
import { announcementRowJson, audienceNote, composeJson, recipientJson, stateBadge, trackerJson, type RecipientInput, type TrackerInput } from "./announcement-json.ts";

const words = { family: "family", families: "families" };

const recipient = (over: Partial<RecipientInput> = {}): RecipientInput => ({
  id: "r1",
  familyEmail: "maria@example.com",
  familyLabel: "Lopez (Ava, Ruby)",
  sentToEmail: "maria@example.com",
  conversationId: "c1",
  mine: true,
  inTeamChat: false,
  messageId: "m1",
  onApp: true,
  pushReady: false,
  state: "sent",
  needsYou: false,
  needsYouReason: null,
  needsReply: false,
  seenInApp: false,
  lastReply: null,
  error: null,
  bounceReason: null,
  sentAt: "2026-12-01T10:00:00.000Z",
  deliveredAt: null,
  openedAt: null,
  repliedAt: null,
  acknowledgedAt: null,
  acknowledgedBy: null,
  acknowledgedVia: null,
  remindedAt: null,
  bouncedAt: null,
  ...over,
});

const stats = { total: 2, delivered: 1, opened: 0, emailOpens: 0, replied: 0, acknowledged: 1, bounced: 0, failed: 1, needsYou: 1, awaiting: 1, responded: 1 };

const tracker = (over: Partial<TrackerInput> = {}): TrackerInput => ({
  announcement: { id: "a1", subject: "Picture day", body: "Saturday at 8", ask: "ack", createdAt: "2026-12-01T10:00:00.000Z", sentBy: "sam" },
  senderName: "Sam Ortega",
  recipients: [recipient({ state: "acknowledged", acknowledgedAt: "2026-12-01T11:00:00.000Z", acknowledgedBy: "Maria", acknowledgedVia: "app" }), recipient({ id: "r2", state: "failed", error: "Rate limited", needsYou: true, needsYouReason: "Email didn't send" })],
  stats,
  shared: false,
  viewerId: "sam",
  words,
  ...over,
});

test("a list row says what was asked and how many did it", () => {
  const row = announcementRowJson({ id: "a1", subject: "S", ask: "ack", createdAt: "x", total: 10, opened: 4, replied: 2, acknowledged: 5, bounced: 0, failed: 1 });
  assert.equal(row.responded, 7);
  assert.equal(row.respondedLabel, "7 of 10 responded");
  assert.equal(row.askLabel, "Asked for “Got it”");
  const none = announcementRowJson({ id: "a2", subject: "S", ask: "none", createdAt: "x", total: 3, opened: 1, replied: 2, acknowledged: 0, bounced: 0, failed: 0 });
  assert.equal(none.respondedLabel, "1 of 3 opened");
});

test("the compose form carries the asks and limits", () => {
  const c = composeJson({ families: [{ email: "a@b.c", label: "A", onApp: true }], from: "Sam <x@y>", hasOwnAddress: false, emailConfigured: true, redirectedTo: null, words });
  assert.deepEqual(c.asks.map((a) => a.value), ["none", "ack", "reply"]);
  assert.equal(c.limits.subject, 150);
  assert.deepEqual(Object.keys(c.families[0]), ["email", "label", "onApp"]);
});

test("every family means the team chat, fewer means private threads", () => {
  assert.match(audienceNote(3, 3, words)!, /team chat/);
  assert.match(audienceNote(1, 3, words)!, /privately/);
  assert.equal(audienceNote(0, 3, words), null);
});

test("an email open is only probable, an app read is seen", () => {
  assert.equal(stateBadge({ state: "opened", seenInApp: false }, true).text, "Probably opened");
  assert.equal(stateBadge({ state: "opened", seenInApp: true }, false).text, "Seen in app");
  assert.equal(stateBadge({ state: "failed", seenInApp: false }, false).tone, "danger");
});

test("a recipient leaves out the Got it token and keeps someone else's thread out", () => {
  const raw = { ...recipient({ mine: false, conversationId: "c9" }), ackToken: "secret", resendEmailId: "re_1" } as RecipientInput;
  const r = recipientJson(raw, "ack", false);
  assert.equal(JSON.stringify(r).includes("secret"), false);
  assert.equal(JSON.stringify(r).includes("re_1"), false);
  assert.equal(r.conversationId, null);
  const shared = recipientJson(recipient({ mine: false, inTeamChat: true, conversationId: "team", messageId: "m7" }), "ack", false);
  assert.equal(shared.conversationId, "team");
  assert.equal(shared.messageId, "m7");
});

test("the timeline lists what happened, with how Got it came", () => {
  const r = recipientJson(recipient({ acknowledgedAt: "2026-12-01T11:00:00.000Z", acknowledgedBy: "Maria", acknowledgedVia: "email" }), "ack", false);
  assert.deepEqual(r.timeline.map((s) => s.label), ["Sent", "Got it from Maria (email link)"]);
});

test("quiet follows what was asked", () => {
  assert.equal(recipientJson(recipient({ openedAt: "x", state: "opened" }), "ack", true).quiet, true);
  assert.equal(recipientJson(recipient({ openedAt: "x", state: "opened" }), "none", true).quiet, false);
  assert.equal(recipientJson(recipient({ state: "failed" }), "ack", true).quiet, false);
});

test("only the sender reminds and sends again", () => {
  const mine = trackerJson(tracker());
  assert.equal(mine.remind?.label, "Remind 1 family who hasn't responded");
  assert.equal(mine.retry?.label, "Send again to 1 family whose email didn't send");
  assert.equal(mine.othersNote, null);
  const theirs = trackerJson(tracker({ viewerId: "priya" }));
  assert.equal(theirs.remind, null);
  assert.equal(theirs.retry, null);
  assert.match(theirs.othersNote!, /Sam Ortega's private messages/);
  assert.equal(trackerJson(tracker({ viewerId: "priya", shared: true })).othersNote, null);
});

test("the filters and summary match the web's", () => {
  const t = trackerJson(tracker());
  assert.deepEqual(t.filters.map((f) => f.value), ["needs", "quiet", "replied", "ack", "all"]);
  assert.equal(t.filters[1].label, "Waiting");
  assert.equal(t.defaultFilter, "needs");
  assert.equal(t.summary.percent, 50);
  assert.equal(t.summary.opened, null);
  const reply = trackerJson(tracker({ announcement: { ...tracker().announcement, ask: "none" } }));
  assert.deepEqual(reply.filters.map((f) => f.value), ["needs", "quiet", "replied", "all"]);
  assert.equal(reply.filters[1].label, "No response");
});

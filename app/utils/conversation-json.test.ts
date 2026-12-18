import { test } from "node:test";
import assert from "node:assert/strict";
import { channelAboutJson, channelAudiencesJson, conversationJson, conversationRowJson, groupAboutJson, messageJson, pickerOptionJson, receiptsJson, sendRefusal, threadWords, type MemberInput, type MessageInput, type ThreadWordsInput } from "./conversation-json.ts";

const base: ThreadWordsInput = {
  kind: "team",
  teamName: "Rockets",
  adult: false,
  other: null,
  group: null,
  channel: null,
  canPost: true,
  canReply: true,
};

const message = (over: Partial<MessageInput> = {}): MessageInput => ({
  id: "m1",
  senderId: "u-coach",
  senderName: "Sam Ortega",
  senderRole: "coach",
  body: "Practice is on",
  createdAt: "2026-12-02 22:10:00",
  viaEmail: false,
  clientId: null,
  announcement: null,
  eventNotice: null,
  taskNotice: null,
  parentId: null,
  deleted: false,
  reactions: [],
  thread: null,
  ...over,
});

test("thread words: team chat, youth and adult", () => {
  assert.deepEqual(threadWords(base), {
    title: "Team chat",
    subtitle: "Rockets · every family and coach can see this",
    emptyText: "No messages yet. Say hi to the team.",
    placeholder: "Message the team",
    readOnly: null,
    postNote: null,
  });
  assert.equal(threadWords({ ...base, adult: true }).subtitle, "Rockets · every player and coach can see this");
});

test("thread words: a private thread names the staff member", () => {
  const w = threadWords({ ...base, kind: "direct", other: { name: "Sam Ortega", firstName: "Sam" } });
  assert.equal(w.title, "Sam Ortega");
  assert.equal(w.subtitle, "Rockets · private: only you and Sam");
  assert.equal(w.placeholder, "Message Sam");
  const left = threadWords({ ...base, kind: "direct", other: { name: "Sam Ortega", firstName: "Sam" }, canPost: false, canReply: false });
  assert.equal(left.readOnly, "Sam is no longer on the team staff, so you can't send messages here.");
});

test("thread words: groups and channels", () => {
  const g = threadWords({ ...base, kind: "group", group: { title: "Saturday carpool", subtitle: "3 people" } });
  assert.equal(g.title, "Saturday carpool");
  assert.equal(g.subtitle, "Rockets · 3 people · only they can see it");
  const c = threadWords({ ...base, kind: "channel", channel: { name: "tournament-weekend", topic: null, summary: "Everyone" }, canPost: false });
  assert.equal(c.title, "# tournament-weekend");
  assert.equal(c.subtitle, "Rockets · Everyone");
  assert.equal(c.postNote, "Only staff post here. You can react and reply in a thread.");
  assert.equal(c.readOnly, null);
  const archived = threadWords({ ...base, kind: "channel", channel: { name: "x", topic: "t", summary: "s" }, canPost: false, canReply: false });
  assert.equal(archived.readOnly, "This channel is archived.");
});

test("send refusal: read only, only staff post, words not allowed", () => {
  const ok = { kind: "team" as const, canPost: true, canReply: true, replyTo: null, body: "See you Saturday" };
  assert.equal(sendRefusal(ok), null);
  assert.equal(sendRefusal({ ...ok, kind: "direct", canPost: false, canReply: false }), "They're no longer on the team staff");
  assert.equal(sendRefusal({ ...ok, kind: "channel", canPost: false, canReply: false }), "This channel is archived");
  assert.equal(sendRefusal({ ...ok, kind: "channel", canPost: false }), "Only staff post in this channel");
  // A reply in a thread is fine in an "only staff post" channel
  assert.equal(sendRefusal({ ...ok, kind: "channel", canPost: false, replyTo: "m1" }), null);
});

test("list rows: a staff member not written to yet has no id and says how to start", () => {
  const row = conversationRowJson({
    id: "",
    kind: "direct",
    teamId: "t1",
    teamName: "Rockets",
    title: "Priya Shah",
    subtitle: "Rockets · private",
    lastMessageAt: null,
    lastMessagePreview: null,
    unread: 0,
    staffRole: "assistant-coach",
    staffUserId: "u-priya",
  });
  assert.equal(row.id, null);
  assert.deepEqual(row.start, { teamId: "t1", staffId: "u-priya" });
  assert.equal(row.audience, null);
  const started = conversationRowJson({ ...row, id: "c1", kind: "channel", audience: "everyone", staffUserId: "u-priya", unread: 2 } as never);
  assert.equal(started.start, null);
  assert.equal(started.audience, "everyone");
});

test("list rows carry nothing web-only", () => {
  const row = conversationRowJson({
    id: "c1", kind: "team", teamId: "t1", teamName: "Rockets", title: "Team chat", subtitle: "Rockets · everyone",
    lastMessageAt: null, lastMessagePreview: null, unread: 0,
    // What a ConversationSummary also has
    ...({ needsReply: true, emailOnly: true, href: "/family/messages/with/x/y" } as object),
  });
  assert.deepEqual(Object.keys(row).sort(), ["audience", "emailOnly", "id", "kind", "lastMessageAt", "lastMessagePreview", "staffRole", "start", "subtitle", "teamId", "teamName", "title", "unread"]);
});

test("conversation header: words, posting and the reaction choices", () => {
  const c = conversationJson({ ...base, id: "c1", teamId: "t1", staffRole: "coach", reactions: ["❤️", "👍"] });
  assert.equal(c.title, "Team chat");
  assert.equal(c.staffRole, null); // Only a private thread has one
  assert.deepEqual(c.reactions, ["❤️", "👍"]);
  assert.equal(c.canPost, true);
});

test("messages: Got it on an announcement this family answered", () => {
  const m = message({ announcement: { id: "a1", subject: "Cup", ask: "ack" } });
  assert.deepEqual(messageJson(m, { viewerId: "u-me", kind: "team", acknowledged: new Set(["m1"]) }).announcement, {
    id: "a1", subject: "Cup", ask: "ack", acknowledged: true,
  });
  assert.equal(messageJson(m, { viewerId: "u-me", kind: "team", acknowledged: new Set() }).announcement?.acknowledged, false);
});

test("messages: what can be deleted and reported", () => {
  const ctx = { viewerId: "u-me", kind: "direct" as const, acknowledged: new Set<string>() };
  const mine = messageJson(message({ senderId: "u-me" }), ctx);
  assert.equal(mine.mine, true);
  assert.equal(mine.canDelete, true);
  assert.equal(mine.canReport, false);
  const theirs = messageJson(message(), ctx);
  assert.equal(theirs.canDelete, false);
  assert.equal(theirs.canReport, true);
  // Not in the team chat, and never an email reply
  assert.equal(messageJson(message({ senderId: "u-me" }), { ...ctx, kind: "team" }).canDelete, false);
  assert.equal(messageJson(message({ senderId: "u-me", viaEmail: true }), ctx).canDelete, false);
  // An email reply from a family with no account has no sender id: reportable, not deletable
  const email = messageJson(message({ senderId: null, viaEmail: true }), ctx);
  assert.equal(email.mine, false);
  assert.equal(email.canReport, true);
});

test("messages: a deleted one keeps its place and nothing else", () => {
  const m = messageJson(
    message({ deleted: true, body: "", reactions: [{ emoji: "❤️", count: 1, mine: true, names: ["You"] }], thread: { count: 2, lastAt: "x", names: ["Lin"] } }),
    { viewerId: "u-me", kind: "team", acknowledged: new Set() }
  );
  assert.equal(m.body, "");
  assert.deepEqual(m.reactions, []);
  assert.equal(m.thread?.count, 2);
  assert.equal(m.canReport, false);
});

test("messages carry nothing staff-only", () => {
  const m = messageJson(
    message({ ...({ emailError: "bounced", fullEmail: "whole email", emailedTo: "x@y" } as object) }),
    { viewerId: "u-me", kind: "direct", acknowledged: new Set() }
  );
  for (const key of ["emailError", "fullEmail", "emailedTo", "senderIsCoach"]) assert.equal(key in m, false, key);
});

test("read receipts go to the apps with marks as objects", () => {
  const json = receiptsJson({
    kind: "direct",
    participants: 2,
    readers: [{ userId: "u1", name: "Sam", upTo: "m2", marks: [["m1", "2026-12-14 18:00:00"], ["m2", "2026-12-14 18:05:00"]] }],
  });
  assert.deepEqual(json, {
    kind: "direct",
    participants: 2,
    readers: [{ userId: "u1", name: "Sam", upTo: "m2", marks: [{ upTo: "m1", at: "2026-12-14 18:00:00" }, { upTo: "m2", at: "2026-12-14 18:05:00" }] }],
  });
});

const member = (id: string, userId: string | null, name: string, role: MemberInput["role"] = null, pending = false): MemberInput => ({
  id, userId, name, detail: role ? "" : `${name.split(" ")[0]}'s family`, role, pending,
});

test("a group's people: you, the organizer, and only the organizer gets people to add", () => {
  const input = {
    name: null,
    members: [member("m1", "u1", "Jordan Kim"), member("m2", "u2", "Maria Lopez"), member("m3", null, "Wei Chen", null, true)],
    managerId: "u1",
    canManage: false,
    addable: [{ key: "f:abc", kind: "family" as const, name: "Lin Chen", detail: "Mia's family", role: null, onApp: true }],
  };
  const json = groupAboutJson(input, "u2");
  assert.deepEqual(json.members.map((m) => [m.name, m.you, m.organizer, m.pending]), [
    ["Jordan Kim", false, true, false],
    ["Maria Lopez", true, false, false],
    ["Wei Chen", false, false, true],
  ]);
  assert.deepEqual(json.addable, [], "Nobody but the organizer sees who could be added");
  assert.equal(groupAboutJson({ ...input, canManage: true }, "u1").addable[0].key, "f:abc");
  assert.ok(!JSON.stringify(json).includes("@"), "Never an email");
});

test("a channel as a family sees it", () => {
  const json = channelAboutJson(
    { name: "tournament-weekend", topic: "Hotels and rides", summary: "Everyone on the team", staffOnlyPosts: true, archived: false, members: [], canLeave: false },
    "u2"
  );
  assert.equal(json.kind, "channel");
  assert.equal(json.canLeave, false);
  assert.equal(json.topic, "Hotels and rides");
  assert.equal(json.canManage, false);
  assert.equal(json.audience, null, "A family isn't told the channel's settings");
});

test("a channel as staff manage it", () => {
  const input = {
    name: "tournament-weekend", topic: null, audience: "families" as const, audienceLabel: "Staff and some families", summary: "Staff and 2 families",
    staffOnlyPosts: false, archived: false, members: [], canLeave: false, canManage: true,
    addable: [{ key: "f:abc", kind: "family" as const, name: "Lopez family", detail: "Ava", role: null, onApp: true }],
  };
  const json = channelAboutJson(input, "sam");
  assert.equal(json.canManage, true);
  assert.equal(json.audience, "families");
  assert.equal(json.addable[0].key, "f:abc");
  assert.deepEqual(channelAboutJson({ ...input, archived: true }, "sam").addable, [], "Archived: nobody to add until it's back");
  assert.deepEqual(channelAboutJson({ ...input, canManage: false }, "sam").addable, []);
});

test("the channel audiences say which pick people", () => {
  const opts = { everyone: { label: "E", detail: "e" }, staff: { label: "S", detail: "s" }, families: { label: "F", detail: "f" }, private: { label: "P", detail: "p" } };
  const json = channelAudiencesJson(opts);
  assert.deepEqual(json.map((a) => a.value), ["everyone", "staff", "families", "private"]);
  assert.deepEqual(json.filter((a) => a.picks).map((a) => a.value), ["families", "private"]);
  assert.equal(json.find((a) => a.familiesOnly)?.value, "families");
});

test("picker options say whether someone is a player on an adult team", () => {
  assert.equal(pickerOptionJson({ key: "u:1", kind: "staff", name: "Sam", detail: "", role: "coach", onApp: true }).player, false);
});

test("the staff side of a private thread", () => {
  const onApp = threadWords({ ...base, kind: "direct", other: { name: "Maria Lopez", firstName: "Maria" }, staffView: { kids: "Ava & Ruby", onApp: true, family: "family" } });
  assert.equal(onApp.title, "Maria Lopez");
  assert.equal(onApp.subtitle, "Ava & Ruby · private: only you and this family");
  assert.equal(onApp.placeholder, "Message Maria");
  const byEmail = threadWords({ ...base, kind: "direct", other: null, staffView: { kids: "Emma", onApp: false, family: "family" } });
  assert.equal(byEmail.title, "Family");
  assert.equal(byEmail.subtitle, "Emma · by email, not on the app yet · only you see this");
  assert.match(byEmail.emptyText, /by email/);
});

test("delivery goes only to staff in a private thread", () => {
  const delivery = { email: "maria@example.com", pushReady: false, emailConfigured: true };
  const header = { ...base, kind: "direct" as const, id: "c1", teamId: "t1", staffRole: null, reactions: [] };
  assert.deepEqual(conversationJson({ ...header, side: "staff", delivery }).delivery, delivery);
  assert.equal(conversationJson({ ...header, side: "parent", delivery }).delivery, null);
  assert.equal(conversationJson({ ...header, kind: "team", side: "staff", delivery }).delivery, null);
  assert.equal(conversationJson(header).side, "parent");
});

test("your own message's email copy, never anyone else's", () => {
  const ctx = { viewerId: "u-me", kind: "direct" as const, acknowledged: new Set<string>() };
  assert.deepEqual(messageJson(message({ senderId: "u-me", emailError: "Bounced" }), ctx).email, { sentTo: null, error: "Bounced" });
  assert.deepEqual(messageJson(message({ senderId: "u-me", emailedTo: "m@x.com" }), ctx).email, { sentTo: "m@x.com", error: null });
  assert.equal(messageJson(message({ senderId: "u-me" }), ctx).email, null);
  assert.equal(messageJson(message({ emailError: "Bounced", emailedTo: "m@x.com" }), ctx).email, null);
});

test("rows say when a family is email only", () => {
  const row = { id: "c1", kind: "direct" as const, teamId: "t", teamName: "R", title: "Emma's family", subtitle: "", lastMessageAt: null, lastMessagePreview: null, unread: 0 };
  assert.equal(conversationRowJson(row).emailOnly, false);
  assert.equal(conversationRowJson({ ...row, emailOnly: true }).emailOnly, true);
});

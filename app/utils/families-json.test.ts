import { test } from "node:test";
import assert from "node:assert/strict";
import { familiesJson, familyDetailJson, householdFormJson, inviteAction, parentJson, roleHint, type FamilyRowInput } from "./families-json.ts";

const today = "2026-12-17";

const row = (over: Partial<FamilyRowInput> = {}): FamilyRowInput => ({
  email: "maria@example.com",
  parentNames: ["Maria Lopez"],
  kids: [{ id: "p1", name: "Ava Lopez", linked: true, reached: true, guestUntil: null }],
  status: "joined",
  invitedAt: null,
  inviteUrl: null,
  staffInvite: null,
  account: { userId: "u1", staffRole: null, isOwner: false },
  key: "f:abc",
  ...over,
});

test("the invite button says what it will do", () => {
  assert.equal(inviteAction(row({ status: "not-invited", account: null }), false)?.label, "Invite");
  assert.equal(inviteAction(row({ status: "not-invited", account: null }), false)?.primary, true);
  assert.equal(inviteAction(row({ status: "invited", account: null }), false)?.label, "Resend");
  assert.equal(inviteAction(row({ status: "expired", account: null }), false)?.label, "Send new link");
  assert.equal(inviteAction(row(), false), null, "On the app with every kid linked: nothing to send");
  const sibling = row({ kids: [...row().kids, { id: "p2", name: "Ruby Lopez", linked: false, reached: true, guestUntil: null }] });
  assert.equal(inviteAction(sibling, false)?.label, "Link new kids");
});

test("only the owner resends a coach invite", () => {
  const coachInvite = row({ status: "invited", staffInvite: "assistant-coach", account: null });
  assert.equal(inviteAction(coachInvite, false), null);
  assert.equal(inviteAction(coachInvite, true)?.label, "Resend");
  const json = parentJson(coachInvite, true, "youth");
  assert.deepEqual(json.staffInvite, { value: "assistant-coach", label: "Assistant coach" });
  assert.match(json.note!, /^Coach invite sent\./);
});

test("the owner picks a role once a parent is on the app, never Parent for themselves", () => {
  assert.equal(parentJson(row(), false, "youth").role, null, "Staff who aren't the owner see no picker");
  assert.equal(parentJson(row({ account: null, status: "invited" }), true, "youth").role, null, "Not on the app yet");
  const parent = parentJson(row({ account: { userId: "u1", staffRole: "team-manager", isOwner: false } }), true, "youth");
  assert.equal(parent.role?.current, "team-manager");
  assert.deepEqual(parent.role?.choices.map((c) => c.value), ["parent", "coach", "assistant-coach", "team-manager"]);
  const owner = parentJson(row({ account: { userId: "u1", staffRole: "coach", isOwner: true } }), true, "youth");
  assert.deepEqual(owner.role?.choices.map((c) => c.value), ["coach", "assistant-coach", "team-manager"]);
  assert.equal(parentJson(row(), true, "adult").role?.choices[0].label, "Player");
});

test("a parent's line warns about an expired link and kids not linked", () => {
  const expired = parentJson(row({ status: "expired", account: null }), false, "youth");
  assert.equal(expired.badge.text, "Invite expired");
  assert.equal(expired.noteTone, "warning");
  const unlinked = parentJson(row({ kids: [{ id: "p1", name: "Ava Lopez", linked: false, reached: false, guestUntil: null }] }), false, "youth");
  assert.equal(unlinked.note, "Not linked yet: Ava");
  assert.equal(parentJson(row(), false, "youth").note, null);
});

test("households group parents of the same kids and count who's on the app", () => {
  const json = familiesJson({
    families: [
      row(),
      row({ email: "luis@example.com", parentNames: ["Luis Lopez"], status: "not-invited", account: null }),
      row({ email: "raj@example.com", parentNames: ["Raj Patel"], status: "invited", account: null, kids: [{ id: "p3", name: "Sofia Patel", linked: false, reached: false, guestUntil: "2026-12-21" }] }),
    ],
    missing: [{ id: "p9", name: "Noah Reyes" }],
    kind: "youth",
    isOwner: false,
    toInvite: 1,
    emailConfigured: false,
    today,
  });
  assert.equal(json.households.length, 2);
  assert.deepEqual(json.households[0].parents.map((p) => p.email), ["maria@example.com", "luis@example.com"]);
  assert.equal(json.households[1].guestLabel, "Guest until Mon, Dec 21");
  assert.equal(json.words.summary, "1 of 2 families are on the app. Parents RSVP their kids to games and practices and get team messages.");
  assert.equal(json.inviteAll?.label, "Invite 1 parent");
  assert.match(json.words.noEmail!, /aren't emailed/);
  assert.deepEqual(json.missing, [{ id: "p9", name: "Noah Reyes" }]);
});

test("an adult team says players", () => {
  const json = familiesJson({ families: [], missing: [], kind: "adult", isOwner: true, toInvite: 2, emailConfigured: true, today });
  assert.equal(json.words.title, "Players");
  assert.equal(json.inviteAll?.label, "Invite 2 players");
  assert.equal(json.words.noEmail, null);
});

test("a family's page names each kid's answer only when there are several", () => {
  const base = {
    email: "maria@example.com",
    label: "Ava & Ruby's family",
    parentNames: ["Maria Lopez"],
    kids: [{ id: "p1", name: "Ava Lopez", linked: true }],
    status: "joined" as const,
    inviteUrl: null,
    reach: "push" as const,
    announcements: [{ id: "a1", subject: "Picture day", createdAt: "2026-12-10T17:00:00Z", state: "acknowledged" as const }],
    notesEmail: "maria@example.com",
    notesCount: 2,
    key: "f:abc",
    invite: null,
    kind: "youth" as const,
  };
  const one = familyDetailJson({
    ...base,
    upcoming: [{ key: "game-g1", type: "game", id: "g1", title: "vs Hawks", date: "2026-12-19", time: "09:00", answers: [{ playerId: "p1", name: "Ava", status: "yes" }] }],
  });
  assert.equal(one.upcoming[0].answers[0].text, "Going");
  assert.equal(one.reach, "Gets a notification for your messages");
  assert.deepEqual(one.announcements[0].badge, { text: "Got it", tone: "success" });
  assert.deepEqual(one.notes, { email: "maria@example.com", count: 2 });
  const two = familyDetailJson({
    ...base,
    upcoming: [{ key: "game-g1", type: "game", id: "g1", title: "vs Hawks", date: "2026-12-19", time: null, answers: [{ playerId: "p1", name: "Ava", status: null }, { playerId: "p2", name: "Ruby", status: "no" }] }],
  });
  assert.deepEqual(two.upcoming[0].answers.map((a) => a.text), ["Ava: No answer", "Ruby: Can't go"]);
  assert.equal(familyDetailJson({ ...base, upcoming: [], kind: "adult" }).parentNames, null);
});

test("the role hint says what saving will do", () => {
  assert.equal(roleHint({ userId: "u1", isTeamOwner: true }, true, "coach", "coach"), "You own this team, so you're always on the staff.");
  assert.equal(roleHint({ userId: "u1", isTeamOwner: false }, true, "coach", "parent"), "Saving gives them the coach view as coach.");
  assert.match(roleHint(null, false, "assistant-coach", "parent"), /^Saving emails them an invite to join the staff as assistant coach/);
  assert.equal(roleHint({ userId: null, isTeamOwner: false }, false, "parent", "team-manager"), "Saving cancels their coach invite.");
  assert.equal(roleHint({ userId: "u1", isTeamOwner: false }, true, "parent", "coach"), "Saving takes away their coach access. They stay a parent.");
});

test("Edit family starts from the household, Add family from the player picked", () => {
  const roster = [
    { id: "p1", name: "Ava Lopez", guestUntil: null },
    { id: "p2", name: "Noah Reyes", guestUntil: "2026-12-21" },
  ];
  const fresh = householdFormJson({ household: null, preselect: ["p2"], roster, isOwner: true, suggestedGuestUntil: "2026-12-31", today });
  assert.equal(fresh.isNew, true);
  assert.deepEqual(fresh.playerIds, ["p2"]);
  assert.equal(fresh.words.save, "Add family");
  assert.equal(fresh.words.deleteHint, null);
  assert.equal(fresh.roster[1].guestLabel, "Guest until Mon, Dec 21");
  assert.match(fresh.newGuardianRoleHints.coach, /^Saving emails them an invite/);

  const edit = householdFormJson({
    household: {
      guardians: [
        { email: "maria@example.com", name: "Maria Lopez", phone: "", status: "joined", userId: "u1", staffRole: "team-manager", isTeamOwner: false, staffInvite: null },
        { email: "luis@example.com", name: "Luis Lopez", phone: "555", status: "expired", userId: null, staffRole: null, isTeamOwner: false, staffInvite: null },
      ],
      playerIds: ["p1"],
      related: [],
    },
    preselect: [],
    roster,
    isOwner: true,
    suggestedGuestUntil: "2026-12-31",
    today,
  });
  assert.equal(edit.words.title, "Edit family");
  assert.deepEqual(edit.guardians.map((g) => [g.role, g.needsInvite, g.onApp]), [["team-manager", false, true], ["parent", true, false]]);
  assert.equal(edit.guardians[0].roleHints["team-manager"], "Has the coach view as team manager, and is still a parent to these players.");
  assert.match(edit.words.deleteHint!, /^Deletes maria@example.com and luis@example.com/);
});

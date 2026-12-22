import { test } from "node:test";
import assert from "node:assert/strict";
import { arriveChoices, inviteMadeJson, teamSettingsJson, type SettingsIn } from "./team-settings-json.ts";

const words = { family: "family", families: "families", Families: "Families", parent: "parent" };

const settings = (over: Partial<SettingsIn> = {}): SettingsIn => ({
  team: {
    name: "Riverside Rockets",
    kind: "youth",
    format: "9v9",
    ageGroup: "BU12",
    season: "Fall 2026",
    region: "254",
    teamNumber: "4",
    gameArriveMinutes: 30,
    practiceArriveMinutes: 25,
    archivedAt: null,
  },
  role: "owner",
  staff: [
    { userId: "u1", name: "Sam Ortiz", email: "sam@example.com", role: "coach", isOwner: true },
    { userId: "u2", name: null, email: "pat@example.com", role: "team-manager", isOwner: false },
  ],
  pendingInvites: [{ id: "i1", email: "lee@example.com", role: "assistant-coach", url: "https://x/invite/abc", expiresAt: "2026-12-29T07:00:00Z" }],
  playerCount: 12,
  emailConfigured: true,
  ...over,
});

test("the owner manages the staff and sees invites; their own row stays put", () => {
  const json = teamSettingsJson(settings(), "u1", words, "America/Los_Angeles", "/x");
  assert.equal(json.isOwner, true);
  const [sam, pat] = json.staff.members;
  assert.equal(sam.isMe, true);
  assert.equal(sam.canChange, false);
  assert.equal(pat.name, "pat@example.com");
  assert.equal(pat.email, null);
  assert.equal(pat.roleLabel, "Team manager");
  assert.equal(pat.canChange, true);
  assert.equal(json.invites[0].expires, "Expires Dec 28");
  assert.equal(json.invites[0].roleLabel, "Assistant coach");
  assert.ok(json.invite);
  assert.equal(json.archive.canChange, true);
  assert.equal(json.archive.note, null);
});

test("another coach sees the staff but changes none of it", () => {
  const json = teamSettingsJson(settings({ role: "coach" }), "u2", words, "America/Los_Angeles", "/x");
  assert.equal(json.isOwner, false);
  assert.ok(json.staff.members.every((m) => !m.canChange));
  assert.deepEqual(json.invites, []);
  assert.equal(json.invite, null);
  assert.equal(json.kind.canChange, false);
  assert.equal(json.archive.note, "Only the team's owner can archive it.");
});

test("the kind changes only while the team has no players", () => {
  assert.equal(teamSettingsJson(settings(), "u1", words, "UTC", "/x").kind.canChange, false);
  const empty = teamSettingsJson(settings({ playerCount: 0 }), "u1", words, "UTC", "/x");
  assert.equal(empty.kind.canChange, true);
  assert.equal(empty.kind.note, "You can change this until you add players.");
});

test("adult teams have a division and no league details", () => {
  const json = teamSettingsJson(settings({ team: { ...settings().team, kind: "adult" } }), "u1", words, "UTC", "/x");
  assert.equal(json.details.ageGroupLabel, "Division");
  assert.equal(json.details.league, false);
  assert.equal(json.details.placeholders.ageGroup, "Over 30, Div 2");
});

test("arrival choices start with none and keep an unusual stored value", () => {
  const choices = arriveChoices(30, 25);
  assert.deepEqual(choices[0], { minutes: null, label: "No arrival time" });
  assert.ok(choices.some((c) => c.minutes === 25 && c.label === "25 min early"));
  assert.ok(choices.some((c) => c.minutes === 90 && c.label === "1 hr 30 min early"));
  assert.equal(new Set(choices.map((c) => c.minutes)).size, choices.length);
});

test("an invite that wasn't emailed says to send the link", () => {
  const made = { email: "lee@example.com", url: "https://x/i", role: "coach" as const, teamNames: ["Rockets"], skippedTeams: [], emailed: false };
  assert.match(inviteMadeJson(made, false).message, /Email isn't set up yet, so send them this link yourself:$/);
  assert.equal(inviteMadeJson({ ...made, emailed: true }, true).message, "Invite emailed to lee@example.com for Rockets.");
});

import { test } from "node:test";
import assert from "node:assert/strict";
import { changesJson, familyScheduleJson, jobJson, type ScheduleKid } from "./family-schedule.ts";
import type { JobView } from "./jobs.ts";
import type { ScheduleEvent } from "./schedule.ts";

const ME = "u-me";
const kid = (playerId: string, teamId = "t1", guestUntil: string | null = null): ScheduleKid => ({
  playerId,
  name: `${playerId} Kim`,
  teamId,
  teamCode: "abc2345",
  teamName: teamId === "t1" ? "Rockets" : "Comets",
  teamKind: "youth",
  guestUntil,
});
const event = (id: string, over: Partial<ScheduleEvent> = {}): ScheduleEvent => ({
  key: `game-${id}`,
  type: "game",
  id,
  teamId: "t1",
  date: "2026-12-12",
  time: "09:00",
  endTime: null,
  title: "vs Galaxy",
  location: "Field 3",
  homeAway: "home",
  notes: null,
  arriveMinutes: 30,
  arriveBy: "08:30",
  cancelled: false,
  seriesId: null,
  tournament: null,
  ...over,
});
const job = (over: Partial<JobView> = {}): JobView => ({
  id: "j1",
  eventType: "game",
  eventId: "g1",
  title: "Snacks",
  details: null,
  timing: "after",
  mode: "volunteer",
  spots: 2,
  holders: [],
  ...over,
});
const base = {
  today: "2026-12-08",
  userId: ME,
  kids: [kid("mia"), kid("leo")],
  events: [] as ScheduleEvent[],
  answers: [],
  responderNames: new Map<string, string | null>(),
  jobs: {},
  myPlayerIds: ["mia", "leo"],
  changes: {},
  tournaments: [],
  guestTeams: [],
  now: { date: "2026-12-08", time: "12:00" },
  formats: { t1: "9v9" },
};

test("a change says whether there was an earlier value, so null isn't lost", () => {
  assert.deepEqual(changesJson(undefined), []);
  assert.deepEqual(changesJson({ location: null, arriveBy: "08:15" }), [
    { field: "location", was: null },
    { field: "arriveBy", was: "08:15" },
  ]);
  assert.deepEqual(changesJson({ date: "2026-12-05", time: { start: "09:00", end: null } }), [
    { field: "date", was: "2026-12-05" },
    { field: "time", was: "09:00", wasEnd: null },
  ]);
});

test("each kid on the event comes with their answer and who gave it", () => {
  const out = familyScheduleJson({
    ...base,
    events: [event("g1")],
    answers: [
      { playerId: "mia", eventType: "game", eventId: "g1", status: "yes", respondedBy: ME },
      { playerId: "leo", eventType: "game", eventId: "g1", status: "no", respondedBy: "u-dad" },
    ],
    responderNames: new Map([["u-dad", "Chris"]]),
  });
  assert.deepEqual(out.events[0].players, [
    { playerId: "mia", answer: { status: "yes", byMe: true, byName: null } },
    { playerId: "leo", answer: { status: "no", byMe: false, byName: "Chris" } },
  ]);
  assert.equal(out.events[0].canAnswer, true);
});

test("only kids on the event's team, and a guest only up to their last day", () => {
  const kids = [kid("mia"), kid("ava", "t2"), kid("guest", "t1", "2026-12-10")];
  const out = familyScheduleJson({ ...base, kids, events: [event("g1"), event("g2", { date: "2026-12-09" })] });
  assert.deepEqual(out.events[0].players.map((p) => p.playerId), ["mia"]);
  assert.deepEqual(out.events[1].players.map((p) => p.playerId), ["mia", "guest"]);
});

test("cancelled and past events can't be answered and show no changes", () => {
  const out = familyScheduleJson({
    ...base,
    events: [event("g1", { cancelled: true }), event("g2", { date: "2026-12-07" })],
    changes: { "game-g1": { location: "Field 1" }, "game-g2": { location: "Field 1" } },
  });
  assert.equal(out.events[0].canAnswer, false);
  assert.deepEqual(out.events[0].changes, []);
  assert.equal(out.events[1].canAnswer, false);
  assert.deepEqual(out.events[1].changes, [{ field: "location", was: "Field 1" }]);
});

test("a job can be taken while a volunteer spot is open and the family isn't on it", () => {
  const mine = new Set(["mia"]);
  assert.equal(jobJson(job(), mine, true, true).canTake, true);
  assert.equal(jobJson(job(), mine, false, true).canTake, false, "event over or cancelled");
  assert.equal(jobJson(job(), mine, true, false).canTake, false, "no kid on the event to hold the spot");
  assert.equal(jobJson(job({ mode: "assigned" }), mine, true, true).canTake, false);
  const full = job({ spots: 1, holders: [{ signupId: "s1", kind: "family", label: "Ava's family", playerId: "ava", userId: null }] });
  assert.equal(jobJson(full, mine, true, true).openSpots, 0);
  assert.equal(jobJson(full, mine, true, true).canTake, false);
});

test("a spot held under a sibling is the family's to give back", () => {
  const held = job({ holders: [{ signupId: "s1", kind: "family", label: "Mia & Leo's family", playerId: "leo", userId: null }] });
  const out = jobJson(held, new Set(["mia", "leo"]), true, true);
  assert.deepEqual(out.holders, [{ signupId: "s1", label: "Mia & Leo's family", mine: true }]);
  assert.equal(out.canGiveBack, true);
  assert.equal(out.canTake, false);
  assert.equal(jobJson(held, new Set(["mia", "leo"]), false, true).canGiveBack, false);
  // A staff member's spot is never the family's
  const staff = job({ holders: [{ signupId: "s2", kind: "staff", label: "Sam Ortega", playerId: null, userId: "u-coach" }] });
  assert.equal(jobJson(staff, new Set(["mia"]), true, true).holders[0].mine, false);
});

test("tournaments carry how many of the listed games are theirs", () => {
  const t = { id: "tn1", teamId: "t1", name: "Winter Cup", startDate: "2026-12-19", endDate: "2026-12-20", location: null, notes: null };
  const out = familyScheduleJson({
    ...base,
    tournaments: [t],
    events: [event("g1", { tournament: { id: "tn1", name: "Winter Cup" } }), event("g2", { tournament: { id: "tn1", name: "Winter Cup" } }), event("g3")],
  });
  assert.equal(out.tournaments[0].games, 2);
});

test("Next game is the first game not cancelled or over, so a morning game moves on once it ends", () => {
  const events = [
    event("done", { date: "2026-12-08", time: "09:30" }),
    event("p", { key: "practice-p", type: "practice", date: "2026-12-08", time: "18:00" }),
    event("off", { date: "2026-12-09", cancelled: true }),
    event("g2", { date: "2026-12-12" }),
  ];
  // 9v9 runs 75 minutes: 9:30 is over by 10:45
  assert.equal(familyScheduleJson({ ...base, events, now: { date: "2026-12-08", time: "10:44" } }).nextGameKey, "game-done");
  const evening = familyScheduleJson({ ...base, events, now: { date: "2026-12-08", time: "20:00" } });
  assert.equal(evening.nextGameKey, "game-g2");
  assert.equal(evening.events.length, 4, "Today's events stay on the list");
  assert.equal(familyScheduleJson({ ...base, events: [events[0]], now: { date: "2026-12-08", time: "20:00" } }).nextGameKey, null);
});

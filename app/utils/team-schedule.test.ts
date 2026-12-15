import { test } from "node:test";
import assert from "node:assert/strict";
import { staffEventJson, teamScheduleJson, type ScheduleInput, type StaffEventInput } from "./team-schedule.ts";
import type { ScheduleEvent } from "./schedule.ts";

const game = (id: string, gameDate: string, over: Partial<ScheduleInput["games"][number]> = {}): ScheduleInput["games"][number] => ({
  id,
  opponent: "Galaxy",
  gameDate,
  gameTime: "09:00",
  field: "Field 3",
  homeAway: "home",
  notes: null,
  familyNotes: null,
  arriveBy: null,
  tournamentId: null,
  status: "scheduled",
  ...over,
});

const practice = (id: string, practiceDate: string, over: Partial<ScheduleInput["practices"][number]> = {}): ScheduleInput["practices"][number] => ({
  id,
  practiceDate,
  startTime: "17:00",
  endTime: "18:30",
  location: null,
  notes: null,
  arriveBy: null,
  seriesId: null,
  status: "scheduled",
  ...over,
});

const input = (over: Partial<ScheduleInput> = {}): ScheduleInput => ({
  today: "2026-12-15",
  games: [],
  practices: [],
  counts: {},
  expenses: {},
  jobs: {},
  tournaments: [],
  ...over,
});

test("upcoming is in date and time order, with past games apart, most recent first", () => {
  const s = teamScheduleJson(
    input({
      games: [game("g1", "2026-12-01"), game("g2", "2026-12-10"), game("g3", "2026-12-20", { gameTime: "11:00" }), game("g4", "2026-12-20", { gameTime: null })],
      practices: [practice("p1", "2026-12-20", { startTime: "08:00" })],
    }),
    "abc2345",
  );
  assert.deepEqual(
    s.upcoming.map((i) => (i.kind === "event" ? i.event.key : i.tournament.id)),
    ["practice-p1", "game-g3", "game-g4"],
  );
  assert.deepEqual(s.past.map((g) => g.id), ["g2", "g1"]);
  assert.equal(s.webPaths.addGame, "/dashboard/team/abc2345/games/new");
});

test("a tournament sits above its first day's games, or at the top once it's under way", () => {
  const s = teamScheduleJson(
    input({
      games: [game("g1", "2026-12-16"), game("g2", "2026-12-19", { tournamentId: "t2" }), game("g3", "2026-12-19", { tournamentId: "t2" })],
      tournaments: [
        { id: "t1", name: "Winter Cup", startDate: "2026-12-13", endDate: "2026-12-15", location: null },
        { id: "t2", name: "Holiday Classic", startDate: "2026-12-19", endDate: "2026-12-20", location: "Lincoln Park" },
        { id: "t0", name: "Fall Cup", startDate: "2026-11-01", endDate: "2026-11-02", location: null },
      ],
    }),
    "abc2345",
  );
  assert.deepEqual(
    s.upcoming.map((i) => (i.kind === "event" ? i.event.key : `t:${i.tournament.id}`)),
    ["t:t1", "game-g1", "t:t2", "game-g2", "game-g3"],
  );
  const t2 = s.upcoming.find((i) => i.kind === "tournament" && i.tournament.id === "t2");
  assert.ok(t2 && t2.kind === "tournament");
  assert.equal(t2.tournament.games, 2);
  const g2 = s.upcoming.find((i) => i.kind === "event" && i.event.id === "g2");
  assert.ok(g2 && g2.kind === "event");
  assert.deepEqual(g2.event.tournament, { id: "t2", name: "Holiday Classic" });
});

test("each event carries its RSVPs, jobs, expenses and notes; a cancelled one has no RSVPs", () => {
  const s = teamScheduleJson(
    input({
      games: [game("g1", "2026-12-16", { opponent: null, notes: JSON.stringify({ text: "Work on throw-ins", quarterFormations: { 1: 2 } }), familyNotes: "Wear white" })],
      practices: [practice("p1", "2026-12-17", { status: "cancelled", seriesId: "s1" })],
      counts: { "game-g1": { yes: 5, no: 1, maybe: 0, none: 6 }, "practice-p1": { yes: 2, no: 0, maybe: 0, none: 10 } },
      jobs: {
        "game-g1": [
          { id: "j1", eventType: "game", eventId: "g1", title: "Snacks", details: null, timing: null, mode: "volunteer", spots: 2, holders: [{ signupId: "s1", kind: "family", label: "Ava's family", playerId: "x", userId: null }] },
        ],
      },
      expenses: { "game-g1": [{ itemId: "i1", name: "Ref fees", cents: 8500 }] },
    }),
    "abc2345",
  );
  const [g, p] = s.upcoming.map((i) => (i.kind === "event" ? i.event : null));
  assert.ok(g && p);
  assert.equal(g.title, "Game");
  assert.equal(g.coachNotes, "Work on throw-ins");
  assert.equal(g.familyNotes, "Wear white");
  assert.deepEqual(g.rsvps, { yes: 5, no: 1, maybe: 0, none: 6 });
  assert.deepEqual(g.jobs, [{ id: "j1", title: "Snacks", holders: ["Ava's family"], openSpots: 1 }]);
  assert.deepEqual(g.expenses, [{ itemId: "i1", name: "Ref fees", cents: 8500 }]);
  assert.equal(g.webPath, "/dashboard/team/abc2345/rsvps/game/g1");
  assert.equal(p.cancelled, true);
  assert.equal(p.rsvps, null);
  assert.equal(p.weekly, true);
  assert.equal(p.lineupPath, null);
});

const event = (over: Partial<ScheduleEvent> = {}): ScheduleEvent => ({
  key: "game-g1",
  type: "game",
  id: "g1",
  teamId: "t",
  date: "2026-12-20",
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

const eventInput = (over: Partial<StaffEventInput> = {}): StaffEventInput => ({
  event: event(),
  today: "2026-12-15",
  players: [
    { id: "a", name: "Ava", jerseyNumber: 4, status: null, respondedBy: null, familyLinked: false },
    { id: "b", name: "Ben", jerseyNumber: null, status: "no", respondedBy: "Jordan", familyLinked: true },
    { id: "c", name: "Cal", jerseyNumber: 9, status: "yes", respondedBy: "Sam", familyLinked: true },
    { id: "d", name: "Dev", jerseyNumber: 2, status: "maybe", respondedBy: "Lin", familyLinked: true },
    { id: "e", name: "Eli", jerseyNumber: 7, status: "yes", respondedBy: "Maria", familyLinked: true },
  ],
  jobs: [{ id: "j1", eventType: "game", eventId: "g1", title: "Snacks", details: "Oranges", timing: "during", mode: "assigned", spots: 1, holders: [] }],
  familyOptions: [{ value: "player:a", label: "Ava's family" }],
  staffOptions: [{ value: "staff:u1", label: "Sam" }],
  ...over,
});

test("the event page lists Going, Maybe, Can't go, then no reply, with the counts", () => {
  const e = staffEventJson(eventInput(), "abc2345");
  assert.deepEqual(e.players.map((p) => p.id), ["c", "e", "d", "b", "a"]);
  assert.deepEqual(e.rsvps, { yes: 2, maybe: 1, no: 1, none: 1 });
  assert.equal(e.players[0].answeredBy, "Sam");
  assert.equal(e.players[4].onApp, false);
  assert.deepEqual(e.jobs[0].holders, []);
  assert.equal(e.jobs[0].openSpots, 1);
  assert.deepEqual(e.assignable, [
    { key: "player:a", kind: "family", label: "Ava's family" },
    { key: "staff:u1", kind: "staff", label: "Sam" },
  ]);
  assert.equal(e.canAnswer, true);
  assert.equal(e.webPath, "/dashboard/team/abc2345/rsvps/game/g1");
});

test("a past or cancelled event can't be answered or reminded about", () => {
  assert.equal(staffEventJson(eventInput({ event: event({ date: "2026-12-14" }) }), "x").canAnswer, false);
  assert.equal(staffEventJson(eventInput({ event: event({ cancelled: true }) }), "x").canRemindJobs, false);
  assert.equal(staffEventJson(eventInput({ event: event({ date: "2026-12-15" }) }), "x").canAnswer, true);
});

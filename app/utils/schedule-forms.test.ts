import { test } from "node:test";
import assert from "node:assert/strict";
import {
  arriveField,
  arriveOptionsJson,
  gameFormJson,
  jsonForm,
  notifyChangeHint,
  practiceFormJson,
  readGameForm,
  readPracticeDates,
  readPracticeDetails,
  readStatusNotice,
  seriesDates,
  tournamentMovedNote,
  tournamentPageJson,
} from "./schedule-forms.ts";

const game = {
  opponent: "Eagles",
  date: "2027-03-06",
  time: "09:30",
  homeAway: "home",
  field: "Field 2",
  familyNotes: "White jerseys",
  coachNotes: "Mia in goal",
};
const gameForm = (over: Record<string, unknown> = {}) => {
  const b: Record<string, unknown> = { ...game, ...over };
  return jsonForm({ opponent: b.opponent, gameDate: b.date, gameTime: b.time, homeAway: b.homeAway, field: b.field, familyNotes: b.familyNotes, notes: b.coachNotes, arriveMinutes: arriveField(b.arriveMinutes as number | null | undefined) });
};

test("the app's JSON reads like the web form", () => {
  const f = jsonForm({ a: "x", n: 15, yes: true, no: false, none: null, days: [2, 4] });
  assert.equal(f.get("a"), "x");
  assert.equal(f.get("n"), "15");
  assert.equal(f.get("yes"), "1");
  assert.equal(f.get("no"), null);
  assert.equal(f.get("none"), null);
  assert.equal(f.get("missing"), null);
  assert.deepEqual(f.getAll!("days"), ["2", "4"]);
  assert.deepEqual(f.getAll!("missing"), []);
});

test("arrival: missing or null follows the team default, 0 is none, minutes stay", () => {
  for (const [sent, stored] of [[undefined, null], [null, null], [0, 0], [45, 45]] as const) {
    const r = readGameForm(gameForm({ arriveMinutes: sent }));
    assert.ok("values" in r);
    assert.equal(r.values.arriveMinutes, stored);
  }
  assert.deepEqual(readGameForm(gameForm({ arriveMinutes: 500 })), { error: "Pick when to arrive" });
});

test("a game needs an opponent, a date, a real time and home or away", () => {
  assert.deepEqual(readGameForm(gameForm({ opponent: "  " })), { error: "Opponent is required" });
  assert.deepEqual(readGameForm(gameForm({ date: "3/6/2027" })), { error: "Game date is required" });
  assert.deepEqual(readGameForm(gameForm({ time: "9:30 AM" })), { error: "Game time must look like 09:30" });
  assert.deepEqual(readGameForm(gameForm({ homeAway: null })), { error: "Home/Away selection is required" });
  const ok = readGameForm(gameForm({ time: null, field: "" }));
  assert.ok("values" in ok);
  assert.equal(ok.values.gameTime, null);
  assert.equal(ok.values.field, null);
  assert.equal(ok.notesText, "Mia in goal");
});

test("practice times: an end needs a start, and comes after it", () => {
  const f = (startTime: string | null, endTime: string | null) => readPracticeDetails(jsonForm({ startTime, endTime }));
  assert.deepEqual(f(null, "19:00"), { error: "Add a start time too" });
  assert.deepEqual(f("19:00", "17:30"), { error: "End time must be after the start time" });
  assert.deepEqual(f("5:30", null), { error: "Start time must look like 17:30" });
  const ok = f("17:30", null);
  assert.ok("values" in ok);
  assert.equal(ok.values.endTime, null);
});

test("a weekly series falls on the weekdays picked, and keeps to the limit", () => {
  // 2027-03-01 is a Monday
  assert.deepEqual(seriesDates("2027-03-01", "2027-03-14", [2, 4]), ["2027-03-02", "2027-03-04", "2027-03-09", "2027-03-11"]);
  const weekly = (over: Record<string, unknown>) => readPracticeDates(jsonForm({ repeat: "weekly", startDate: "2027-03-01", endDate: "2027-03-14", weekday: [2, 4], ...over }));
  const ok = weekly({});
  assert.ok("dates" in ok);
  assert.equal(ok.dates.length, 4);
  assert.deepEqual(ok.weekdays, [2, 4]);
  assert.deepEqual(weekly({ weekday: [] }), { error: "Pick at least one day of the week" });
  assert.deepEqual(weekly({ endDate: "2027-02-01" }), { error: "The last date must be after the first" });
  assert.deepEqual(weekly({ endDate: "2027-03-01", weekday: [0] }), { error: "None of those days fall between the two dates" });
  assert.match((weekly({ endDate: "2029-03-01", weekday: [0, 1, 2] }) as { error: string }).error, /more than 80/);
  const once = readPracticeDates(jsonForm({ repeat: "once", startDate: "2027-03-02", weekday: [1] }));
  assert.deepEqual(once, { repeat: false, dates: ["2027-03-02"], weekdays: [] });
});

test("the cancel notice needs words only when it's sent", () => {
  assert.deepEqual(readStatusNotice(jsonForm({ notify: false }), "families"), { notify: false, title: "", body: "" });
  assert.deepEqual(readStatusNotice(jsonForm({ notify: true, title: "Off" }), "families"), { error: "Write a title and a message, or untick Notify families" });
  assert.match((readStatusNotice(jsonForm({ notify: true, title: "x".repeat(61), body: "y" }), "families") as { error: string }).error, /under 60/);
});

test("arrive options keep an unusual stored value and say what the default is", () => {
  const options = arriveOptionsJson(30, 25);
  assert.deepEqual(options[0], { minutes: null, label: "Team default (30 min early)" });
  assert.deepEqual(options[1], { minutes: 0, label: "No arrival time" });
  assert.ok(options.some((o) => o.minutes === 25));
  assert.equal(arriveOptionsJson(null, null)[0].label, "Team default (no arrival time)");
});

test("the game form starts from a tournament, and edits keep the game's own arrival choice", () => {
  const cup = { id: "t1", name: "Cup", startDate: "2027-03-06", endDate: "2027-03-07" };
  const fresh = gameFormJson({ kind: "youth", game: null, coachNotes: "", gameArriveDefault: 30, tournaments: [cup], picked: { id: "t1", startDate: "2027-03-06" } });
  assert.equal(fresh.id, null);
  assert.equal(fresh.values.tournamentId, "t1");
  assert.equal(fresh.values.date, "2027-03-06");
  assert.equal(fresh.notify, null);
  assert.equal(fresh.tournaments[0].dates, "Sat, Mar 6 – Sun, Mar 7");

  const row = { id: "g1", opponent: "Eagles", gameDate: "2027-03-06", gameTime: "09:30", field: null, homeAway: "away", familyNotes: null, arriveMinutes: null, tournamentId: null, status: "scheduled" };
  const edit = gameFormJson({ kind: "youth", game: row, coachNotes: "Mia in goal", gameArriveDefault: 30, tournaments: [], reach: { parents: 3, withPush: 2 } });
  assert.equal(edit.values.arriveMinutes, null);
  assert.equal(edit.values.coachNotes, "Mia in goal");
  assert.match(edit.notify!.hint, /notification to 2 parents\. 1 without/);
  const cancelled = gameFormJson({ kind: "youth", game: { ...row, status: "cancelled" }, coachNotes: "", gameArriveDefault: null, tournaments: [], reach: { parents: 3, withPush: 2 } });
  assert.equal(cancelled.notify, null);
});

test("the practice form offers the rest of the series only when there is one", () => {
  const row = { id: "p1", practiceDate: "2027-03-02", startTime: "17:30", endTime: "19:00", location: "Park", notes: null, arriveMinutes: 0, seriesId: "s1", status: "scheduled" };
  const reach = { parents: 0, withPush: 0 };
  const edit = practiceFormJson({ kind: "adult", practice: row, today: "2027-03-01", practiceArriveDefault: 15, following: 4, summary: "Tue, Mar 2", reach });
  assert.equal(edit.laterInSeries, 3);
  assert.equal(edit.series, null);
  assert.equal(edit.values.arriveMinutes, 0);
  assert.equal(edit.statusChange!.to, "cancelled");
  assert.equal(edit.statusChange!.title, "Practice cancelled");
  assert.equal(edit.statusChange!.notifyByDefault, false);
  assert.match(edit.statusChange!.hint, /No players have notifications on yet/);
  const last = practiceFormJson({ kind: "youth", practice: { ...row, status: "cancelled" }, today: "2027-03-01", practiceArriveDefault: null, following: 1, summary: "Tue, Mar 2", reach });
  assert.equal(last.laterInSeries, 0);
  assert.equal(last.statusChange!.to, "scheduled");
  assert.equal(last.notify, null);
  const fresh = practiceFormJson({ kind: "youth", practice: null, today: "2027-03-01", practiceArriveDefault: null });
  assert.deepEqual(fresh.series, { repeat: "weekly", weekdays: [2, 4], endDate: "2027-04-25", max: 80 });
  assert.equal(fresh.values.startTime, "17:30");
  assert.equal(fresh.statusChange, null);
});

test("a tournament's page and what an edit says about games that left it", () => {
  const page = tournamentPageJson({
    teamCode: "abc2345",
    tournament: { id: "t1", name: "Cup", startDate: "2027-03-06", endDate: "2027-03-06", location: null, notes: null },
    games: [{ id: "g1", opponent: null, gameDate: "2027-03-06", gameTime: null, field: null, status: "cancelled" }],
    files: 2,
  });
  assert.equal(page.tournament.dates, "Sat, Mar 6");
  assert.equal(page.games[0].title, "Game");
  assert.equal(page.games[0].cancelled, true);
  assert.equal(page.webPath, "/dashboard/team/abc2345/tournaments/t1");
  assert.equal(tournamentMovedNote(0), null);
  assert.match(tournamentMovedNote(2)!, /^2 games aren't/);
});

test("the notify hint in the web's words", () => {
  assert.equal(
    notifyChangeHint({ parents: 1, withPush: 1 }, "youth"),
    "Posts it in the team chat and sends a notification to 1 parent. A new date, time, place or arrival time shows on their schedule with the old one crossed out. Leave it off for small fixes."
  );
});

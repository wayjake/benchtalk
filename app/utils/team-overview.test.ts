import { test } from "node:test";
import assert from "node:assert/strict";
import { lineupProgress, needsYouItems, teamHomeJson, type OverviewTodo } from "./team-overview.ts";

const youth = { kind: "youth" as const, family: "family", families: "families" };
const adult = { kind: "adult" as const, family: "player", families: "players" };
const none: OverviewTodo = { unreadThreads: [], waiting: [], unmatched: 0, notJoined: 0, familyCount: 0, missingEmail: 0 };
const thread = (n: number) => ({ id: `c${n}`, title: `Family ${n}`, subtitle: "Private", preview: n === 1 ? null : `Hi ${n}`, at: null });

test("nothing waiting is an empty list", () => {
  assert.deepEqual(needsYouItems(none, youth), []);
});

test("unread threads: four, then one line for the rest", () => {
  const items = needsYouItems({ ...none, unreadThreads: [1, 2, 3, 4, 5, 6].map(thread) }, youth);
  assert.deepEqual(items.map((i) => i.kind), ["unread", "unread", "unread", "unread", "moreUnread"]);
  assert.equal(items[0].title, "New from Family 1");
  assert.equal(items[0].detail, "Private", "No preview: the subtitle");
  assert.equal(items[0].path, "messages/c1");
  assert.equal(items[4].title, "2 more unread");
});

test("announcements and families, in the team's words", () => {
  const todo = { ...none, waiting: [{ id: "a1", subject: "Picture day", ask: "ack", awaiting: 3, total: 12 }], notJoined: 2, familyCount: 12, missingEmail: 1 };
  const y = needsYouItems(todo, youth);
  assert.equal(y[0].detail, "3 of 12 families haven't said Got it");
  assert.equal(y[1].title, "2 of 12 families aren't on the app");
  assert.equal(y[2].title, "1 player has no family email");
  const a = needsYouItems({ ...todo, waiting: [{ ...todo.waiting[0], ask: "reply", total: 1 }] }, adult);
  assert.equal(a[0].detail, "3 of 1 player hasn't replied");
  assert.equal(a[1].title, "2 of 12 players aren't on the app");
  assert.equal(a[2].title, "1 player has no email");
  assert.equal(a[2].detail, "Add one so they get messages");
});

test("emails to sort", () => {
  assert.equal(needsYouItems({ ...none, unmatched: 1 }, youth)[0].title, "1 email to sort");
  assert.equal(needsYouItems({ ...none, unmatched: 3 }, youth)[0].title, "3 emails to sort");
});

test("lineup progress", () => {
  assert.equal(lineupProgress([]), "Not started");
  assert.equal(lineupProgress([1, 3]), "2 of 4 quarters");
  assert.equal(lineupProgress([4, 3, 2, 1, 1]), "Ready");
});

test("Home JSON: the next game gets its RSVPs and lineup, the rest come after", () => {
  const counts = { yes: 5, no: 1, maybe: 0, none: 6 };
  const json = teamHomeJson(
    {
      today: "2026-12-15",
      upcomingGames: [
        { id: "g1", opponent: "Blue Thunder", gameDate: "2026-12-20", gameTime: "09:00", field: "Field 3", homeAway: "home" },
        { id: "g2", opponent: "Coastal Rays", gameDate: "2026-12-27", gameTime: null, field: null, homeAway: "away" },
      ],
      nextArriveBy: "08:30",
      plannedQuarters: [2, 1, 2],
      roster: [{ id: "p1", name: "Ava Lopez", jerseyNumber: 7, profilePicture: null }],
      totalGames: 5,
      schedule: [
        { key: "practice-x", type: "practice", id: "x", title: "Practice", date: "2026-12-17", time: "17:30", endTime: "19:00", location: "Field 1", arriveBy: "17:15", counts },
        { key: "game-g1", type: "game", id: "g1", title: "vs Blue Thunder", date: "2026-12-20", time: "09:00", endTime: null, location: "Field 3", arriveBy: "08:30", counts },
      ],
      todo: { unreadThreads: [{ id: "c1", title: "Jordan Kim", subtitle: "Mia's family", preview: "Hi", at: null }], waiting: [], unmatched: 0, notJoined: 0, familyCount: 0, missingEmail: 0 },
    },
    youth,
    "abc2345"
  );
  assert.equal(json.nextGame?.lineup, "2 of 4 quarters");
  assert.deepEqual(json.nextGame?.plannedQuarters, [1, 2]);
  assert.deepEqual(json.nextGame?.rsvps, counts);
  assert.equal(json.nextGame?.arriveBy, "08:30");
  assert.equal(json.comingUp[0].arriveBy, "17:15");
  assert.deepEqual(json.comingUp.map((e) => e.key), ["practice-x"], "The next game isn't listed twice");
  assert.equal(json.laterGames[0].homeAway, "away");
  assert.equal(json.needsYou[0].webPath, "/dashboard/team/abc2345/messages/c1");
  assert.equal(json.needsYou[0].id, "c1");
});

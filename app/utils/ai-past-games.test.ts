import { test } from "node:test";
import assert from "node:assert/strict";
import { compareNewestFirst, gameWhenLabel, isEarlierGame, pastGamesSection } from "./ai-past-games.ts";

const g = (id: string, gameDate: string, gameTime: string | null) => ({ id, gameDate, gameTime });

test("an earlier kickoff the same day counts as an earlier game", () => {
  const current = g("c", "2026-12-20", "14:30");
  assert.equal(isEarlierGame(g("a", "2026-12-20", "11:45"), current), true);
  assert.equal(isEarlierGame(g("b", "2026-12-19", "13:15"), current), true);
  assert.equal(isEarlierGame(g("d", "2026-12-20", "16:00"), current), false);
  assert.equal(isEarlierGame(g("e", "2026-12-21", "08:00"), current), false);
  assert.equal(isEarlierGame(current, current), false);
});

test("same day without a time on either game isn't counted as earlier", () => {
  assert.equal(isEarlierGame(g("a", "2026-12-20", null), g("c", "2026-12-20", "14:30")), false);
  assert.equal(isEarlierGame(g("a", "2026-12-20", "09:00"), g("c", "2026-12-20", null)), false);
});

test("games sort newest first by date, then time", () => {
  const games = [g("1", "2026-12-19", "09:30"), g("2", "2026-12-20", "11:45"), g("3", "2026-12-19", "13:15"), g("4", "2026-12-06", null)];
  assert.deepEqual(games.sort(compareNewestFirst).map((x) => x.id), ["2", "3", "1", "4"]);
});

test("labels the day and time", () => {
  assert.equal(gameWhenLabel("2026-12-19", "13:15"), "Sat Dec 19, 1:15 PM");
  assert.equal(gameWhenLabel("2026-12-20", "00:05"), "Sun Dec 20, 12:05 AM");
  assert.equal(gameWhenLabel("2026-12-20", null), "Sun Dec 20");
});

test("the section names the previous game and writes positions out", () => {
  const names: Record<string, string> = { P1: "Ava", P2: "Leo", P3: "Mia" };
  const text = pastGamesSection(
    [
      {
        gameDate: "2026-12-19",
        gameTime: "13:15",
        opponent: "Region 76",
        quarters: [
          { quarter: 1, formation: "3-2-4-1", field: [{ position: "GK", playerId: "P1" }, { position: "ST", playerId: "P9" }], bench: ["P2"], out: [{ playerId: "P3", reason: "injured" }] },
          { quarter: 2, formation: "3-2-4-1", field: [], bench: [], out: [] },
        ],
      },
      { gameDate: "2026-12-19", gameTime: "09:30", opponent: "Region 50", quarters: [{ quarter: 1, formation: "4-4-2", field: [{ position: "GK", playerId: "P2" }], bench: [], out: [] }] },
    ],
    (id) => names[id],
    { gameDate: "2026-12-20", gameTime: "11:45", opponent: "Region 6" },
  );
  assert.match(text, /THIS GAME: Sun Dec 20, 11:45 AM vs Region 6/);
  assert.match(text, /PREVIOUS GAME: Sat Dec 19, 1:15 PM vs Region 76\n  Q1 \(3-2-4-1\): GK Ava \(P1\) \| Bench: Leo \(P2\) \| Out: Mia \(P3\) injured/);
  assert.match(text, /Game 2 back: Sat Dec 19, 9:30 AM vs Region 50\n  Q1 \(4-4-2\): GK Leo \(P2\)/);
  assert.doesNotMatch(text, /P9/, "a player who left the team is skipped");
  assert.doesNotMatch(text, /Q2/, "a quarter with nobody on the field is left out");
});

test("with no earlier lineups the section says so", () => {
  const text = pastGamesSection([], () => undefined, { gameDate: "2026-12-20", gameTime: null, opponent: "X" });
  assert.match(text, /none of this team's earlier games has a lineup saved/);
});

import { test } from "node:test";
import assert from "node:assert/strict";
import { buildQuarters, lineupJson, positionOnFormation, quarterFormation, readLineupEdit, type LineupAssignmentRow } from "./lineup-json.ts";

const game = { id: "g1", opponent: "Tigers", gameDate: "2026-12-20", gameTime: "09:00", field: "Field 3", homeAway: "home", status: "scheduled" };
const players = ["a", "b", "c", "d"].map((id, i) => ({ id, name: `Player ${id.toUpperCase()}`, jerseyNumber: i + 1, photoUrl: null, preferredPositions: i === 0 ? '["GK"]' : null }));
const on = (playerId: string, positionNumber: number, quarter: number): LineupAssignmentRow => ({ playerId, positionNumber, quarter, isSittingOut: false });
const bench = (playerId: string, quarter: number): LineupAssignmentRow => ({ playerId, positionNumber: 0, quarter, isSittingOut: true });

const page = (assignments: LineupAssignmentRow[], absences: { playerId: string; quarter: number; reason: string }[] = [], saved = {}) =>
  lineupJson({ format: "9v9", game, players, assignments, absences, savedFormations: saved, shareUrl: null, webPath: "/dashboard/team/abc/games/g1/lineup" });

test("each quarter uses its saved formation, else the format's default", () => {
  assert.equal(quarterFormation("9v9", { 2: 1 }, 2), 1);
  assert.equal(quarterFormation("9v9", { 2: 1 }, 1), 0);
  assert.equal(quarterFormation("11v11", {}, 1), 7); // 3-2-4-1
  assert.equal(quarterFormation("9v9", { 1: 99 }, 1), 0); // not in the set any more
});

test("lineupJson places players and counts quarters", () => {
  const out = page([on("a", 1, 1), on("b", 2, 1), bench("c", 1), on("a", 1, 2)], [{ playerId: "d", quarter: 1, reason: "injured" }]);
  assert.equal(out.progress, "2 of 4 quarters");
  assert.equal(out.game.title, "vs Tigers");
  assert.deepEqual(out.quarters[0].field, [{ position: 1, playerId: "a" }, { position: 2, playerId: "b" }]);
  assert.deepEqual(out.quarters[0].bench, ["c"]);
  assert.deepEqual(out.quarters[0].out, [{ playerId: "d", reason: "injured" }]);
  const a = out.players.find((p) => p.id === "a")!;
  assert.equal(a.quartersOn, 2);
  assert.deepEqual(a.positions, ["GK"]);
  assert.equal(out.players.find((p) => p.id === "d")!.quartersOut, 1);
  assert.equal(out.quarters[0].changes, null);
  assert.equal(out.formations.length, 5);
});

test("out wins over the field, and a position off the formation is dropped", () => {
  const qs = buildQuarters("9v9", new Set(["a", "b"]), [on("a", 1, 1), on("b", 11, 1)], [{ playerId: "a", quarter: 1, reason: "absent" }], {});
  assert.equal(qs[0].field.size, 0); // a is out; 3-3-2 has no number 11
  assert.equal(qs[0].out.get("a"), "absent");
});

test("changes going into a quarter: coming on, going off, moving", () => {
  const out = page([on("a", 1, 1), on("b", 2, 1), on("a", 2, 2), on("b", 1, 2), on("c", 3, 2), bench("b", 3), on("a", 2, 3), on("c", 3, 3)]);
  const q2 = out.quarters[1].changes!;
  assert.deepEqual(q2.comingOn, [{ playerId: "c", position: 3 }]);
  assert.deepEqual(q2.moving.map((m) => m.playerId).sort(), ["a", "b"]);
  const q3 = out.quarters[2].changes!;
  assert.deepEqual(q3.goingOff, [{ playerId: "b", position: 1 }]);
});

test("readLineupEdit checks what the app sends", () => {
  assert.deepEqual(readLineupEdit({ action: "assign", quarter: 2, playerId: "a", position: 4 }, "9v9"), { action: "assign", quarter: 2, playerId: "a", position: 4 });
  assert.ok("error" in readLineupEdit({ action: "assign", quarter: 5, playerId: "a", position: 4 }, "9v9"));
  assert.ok("error" in readLineupEdit({ action: "bench", quarter: 1 }, "9v9"));
  assert.deepEqual(readLineupEdit({ action: "out", quarters: [3, 1, 1], playerId: "a", reason: "injured" }, "9v9"), { action: "out", quarters: [1, 3], playerId: "a", reason: "injured" });
  assert.ok("error" in readLineupEdit({ action: "out", quarters: [1], playerId: "a", reason: "sick" }, "9v9"));
  assert.ok("error" in readLineupEdit({ action: "formation", quarter: 1, formation: 9 }, "9v9"));
  assert.ok("error" in readLineupEdit({ action: "copy", from: 1, to: 1 }, "9v9"));
  assert.deepEqual(readLineupEdit({ action: "share" }, "9v9"), { action: "share" });
  assert.ok("error" in readLineupEdit({ action: "explode" }, "9v9"));
  assert.ok("error" in readLineupEdit(null, "9v9"));
});

test("positionOnFormation follows the quarter's formation", () => {
  assert.equal(positionOnFormation("9v9", {}, 1, 1)?.abbreviation, "GK");
  assert.equal(positionOnFormation("9v9", {}, 1, 11), null);
  assert.equal(positionOnFormation("9v9", { 1: 1 }, 1, 11)?.abbreviation, "LW"); // 3-2-3
});

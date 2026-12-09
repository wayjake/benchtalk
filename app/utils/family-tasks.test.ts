import { test } from "node:test";
import assert from "node:assert/strict";
import { familyTaskRowId, familyTasksJson, type FamilyTaskIn } from "./family-tasks.ts";

const base: FamilyTaskIn = {
  taskId: "t1",
  teamId: "team-a",
  teamName: "Rockets",
  title: "Pay the uniform fee",
  details: null,
  link: null,
  dueDate: "2026-12-05",
  coachConfirms: true,
  state: "open",
  confirmed: false,
  playerIds: ["p1"],
  kidNames: ["Ava"],
};

test("each row gets an id from its task and kids, so a task shown per kid has two rows", () => {
  const out = familyTasksJson({
    tasks: [base, { ...base, playerIds: ["p2"], kidNames: ["Ruby"] }],
    today: "2026-12-09",
    kids: [{ teamId: "team-a", teamKind: "youth" }],
  });
  assert.deepEqual(out.tasks.map((t) => t.id), ["t1:p1", "t1:p2"]);
  assert.equal(familyTaskRowId("t1", ["p2", "p1"]), "t1:p1,p2");
});

test("only whitelisted fields leave", () => {
  const leaky = { ...base, note: "coach only", confirmedBy: "u9" } as FamilyTaskIn;
  const [row] = familyTasksJson({ tasks: [leaky], today: "2026-12-09", kids: [] }).tasks;
  assert.equal("note" in row, false);
  assert.equal("confirmedBy" in row, false);
});

test("counts open tasks and says who they're for", () => {
  const out = familyTasksJson({
    tasks: [base, { ...base, taskId: "t2", state: "waiting" }, { ...base, taskId: "t3", state: "done" }],
    today: "2026-12-09",
    kids: [
      { teamId: "team-a", teamKind: "adult" },
      { teamId: "team-b", teamKind: "adult" },
    ],
  });
  assert.equal(out.open, 1);
  assert.equal(out.justMe, true);
  assert.equal(out.multipleTeams, true);
  assert.equal(out.today, "2026-12-09");
});

test("nobody on a team: an empty list, not 'just me'", () => {
  const out = familyTasksJson({ tasks: [], today: "2026-12-09", kids: [] });
  assert.deepEqual(out, { today: "2026-12-09", justMe: false, multipleTeams: false, open: 0, tasks: [] });
});

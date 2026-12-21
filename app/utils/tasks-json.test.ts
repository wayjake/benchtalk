import { test } from "node:test";
import assert from "node:assert/strict";
import { afterTap, detailRowJson, remindFormJson, remindedText, statusText, taskBoardJson, taskDetailJson, type CellInput } from "./tasks-json.ts";

const today = "2026-12-18";

const task = {
  id: "t1",
  title: "Pay the uniform fee",
  details: null,
  link: null,
  dueDate: "2026-12-10",
  perFamily: true,
  coachConfirms: true,
  assignAll: true,
  assigned: 3,
  done: 1,
  waiting: 1,
  open: 1,
};

const cell = (over: Partial<CellInput> = {}): CellInput => ({
  state: "open",
  confirmed: false,
  familyDoneAt: null,
  familyDoneVia: null,
  confirmedAt: null,
  ...over,
});

test("the board gives each player a mark per task they're on, in task order", () => {
  const second = { ...task, id: "t2", title: "Sign the code of conduct", dueDate: null, perFamily: false, coachConfirms: false };
  const json = taskBoardJson({
    kind: "youth",
    today,
    tasks: [task, second],
    families: [
      {
        key: "p1-p2",
        players: [
          { id: "p1", name: "Ava Lopez", jerseyNumber: 7, cells: { t2: cell({ state: "done", familyDoneAt: "x", familyDoneVia: "app" }), t1: cell({ state: "waiting", familyDoneAt: "x", familyDoneVia: "app" }) } },
          { id: "p2", name: "Leo Lopez", jerseyNumber: null, cells: { t1: cell() } },
        ],
        parents: [
          { email: "maria@example.com", name: "Maria Lopez", onApp: true, open: 1 },
          { email: "jose@example.com", name: "Jose Lopez", onApp: false, open: 2 },
        ],
        open: 1,
        waiting: 1,
      },
    ],
    players: [{ id: "p1", name: "Ava Lopez" }],
    toConfirm: 1,
  });
  assert.deepEqual(json.tasks[0].due, { text: "Due Dec 10", overdue: true });
  assert.equal(json.tasks[1].due, null);
  const [ava, leo] = json.families[0].players;
  assert.deepEqual(ava.marks.map((m) => m.taskId), ["t1", "t2"]);
  assert.equal(ava.marks[0].label, "Family says done, needs a coach to confirm");
  assert.deepEqual(leo.marks.map((m) => m.taskId), ["t1"]);
  assert.equal(json.families[0].label, "Maria Lopez · Jose Lopez");
  // Two parents with something open: each button names theirs
  assert.deepEqual(json.families[0].message.map((m) => m.button), ["Message Maria", "Message Jose"]);
});

test("one parent's button just says Message, and nobody without anything open gets one", () => {
  const json = taskBoardJson({
    kind: "youth",
    today,
    tasks: [task],
    families: [{
      key: "p1",
      players: [],
      parents: [
        { email: "a@example.com", name: "Ann", onApp: true, open: 0 },
        { email: "b@example.com", name: "Bo", onApp: true, open: 1 },
      ],
      open: 1,
      waiting: 0,
    }],
    players: [],
    toConfirm: 0,
  });
  assert.deepEqual(json.families[0].message.map((m) => [m.email, m.button]), [["b@example.com", "Message"]]);
});

test("an adult team says player, and nothing is once per family", () => {
  const json = taskBoardJson({
    kind: "adult",
    today,
    tasks: [task],
    families: [{ key: "p1", players: [{ id: "p1", name: "Sam", jerseyNumber: null, cells: { t1: cell({ state: "waiting", familyDoneAt: "x" }) } }], parents: [], open: 0, waiting: 1 }],
    players: [],
    toConfirm: 1,
  });
  assert.equal(json.tasks[0].perFamily, false);
  assert.equal(json.families[0].label, "No email");
  assert.equal(json.families[0].players[0].marks[0].label, "Player says done, needs a coach to confirm");
  assert.equal(json.words.families, "players");
});

test("a status reads the same as the web's", () => {
  assert.equal(statusText("done", true, "coach"), "Done (checked by a coach)");
  assert.equal(statusText("done", true, "app"), "Done and confirmed");
  assert.equal(statusText("done", false, "app"), "Done by the family");
  assert.equal(statusText("open", false), "Not done");
});

test("a tap confirms, filling in the family side, and taking it back clears only a coach's check", () => {
  const confirmed = afterTap(true, cell());
  assert.equal(confirmed.state, "done");
  assert.equal(confirmed.familyDoneVia, "coach");
  assert.deepEqual(afterTap(true, confirmed), cell());
  // The family checked it themselves: taking back the confirmation leaves their check
  const theirs = afterTap(true, cell({ state: "waiting", familyDoneAt: "x", familyDoneVia: "app" }));
  const back = afterTap(true, theirs);
  assert.equal(back.state, "waiting");
  assert.equal(back.familyDoneVia, "app");
  // Without a coach needed, the family's check alone is done
  assert.equal(afterTap(false, theirs).state, "done");
});

test("a row says who did it, and the times come separately", () => {
  const row = (over = {}) => ({
    playerId: "p1",
    name: "Ava Lopez",
    jerseyNumber: 7,
    family: "Maria Lopez",
    cell: cell({ state: "done", confirmed: true, familyDoneAt: "2026-12-01T10:00:00Z", familyDoneVia: "link", confirmedAt: "2026-12-02T10:00:00Z" }),
    familyDoneBy: null,
    confirmedBy: "Jake",
    note: "Paid cash",
    ...over,
  });
  const json = detailRowJson(row(), "youth");
  assert.deepEqual(json.familyDone, { text: "Done by the family (email link)", at: "2026-12-01T10:00:00Z" });
  assert.deepEqual(json.coachDone, { text: "Confirmed by Jake", at: "2026-12-02T10:00:00Z" });
  assert.equal(json.family, "Maria Lopez");
  // A coach's own check isn't the family's
  const coachOnly = detailRowJson(row({ cell: cell({ state: "done", confirmed: true, familyDoneAt: "x", familyDoneVia: "coach", confirmedAt: "x" }) }), "youth");
  assert.equal(coachOnly.familyDone, null);
  assert.equal(detailRowJson(row({ cell: cell({ state: "done", familyDoneAt: "x", familyDoneVia: "import" }) }), "youth").familyDone?.text, "Marked done in the import");
  assert.equal(detailRowJson(row(), "adult").family, null);
});

test("the page opens on To confirm while anything waits, and hides it when nothing can", () => {
  const detail = (over = {}, summary = { assigned: 3, done: 1, waiting: 1, open: 1 }) =>
    taskDetailJson({ kind: "youth", today, task: { ...task, ...over }, summary, rows: [], unassigned: [] });
  assert.equal(detail().startFilter, "confirm");
  assert.deepEqual(detail().filters.map((f) => f.value), ["confirm", "open", "done", "all"]);
  const plain = detail({ coachConfirms: false }, { assigned: 2, done: 1, waiting: 0, open: 1 });
  assert.equal(plain.startFilter, "all");
  assert.deepEqual(plain.filters.map((f) => f.value), ["open", "done", "all"]);
  assert.equal(detail().scope, "Everyone on the roster, including players added later.");
  assert.equal(detail({ assignAll: false }, { assigned: 1, done: 0, waiting: 0, open: 1 }).scope, "1 picked player.");
  assert.equal(detail().perFamilyNote, "Checking it for one kid checks it for their siblings.");
});

test("the Remind form lists three tasks and counts the rest", () => {
  const json = remindFormJson({
    kind: "youth",
    families: [{
      email: "maria@example.com",
      label: "Ava's family",
      onApp: false,
      tasks: [
        { title: "A", kidNames: [] },
        { title: "B", kidNames: ["Ava"] },
        { title: "C", kidNames: [] },
        { title: "D", kidNames: [] },
        { title: "E", kidNames: [] },
      ],
    }],
    defaults: { subject: "Still to do", body: "Hi" },
    from: "Coach <coach@example.com>",
    emailConfigured: true,
    redirectedTo: null,
  });
  assert.equal(json.families[0].summary, "5 open: A, B (Ava), C and 2 more · not on the app");
  assert.equal(json.families[0].open, 5);
});

test("after a send, the same line as the web", () => {
  assert.equal(remindedText({ messaged: 1, failed: 0 }, "youth"), "Messaged 1 family.");
  assert.equal(remindedText({ messaged: 3, failed: 1 }, "adult"), "Messaged 3 players. 1 email didn't send. Check the Messages tab.");
  assert.equal(remindedText({ messaged: 0, failed: 0 }, "youth"), "Nobody was messaged.");
});

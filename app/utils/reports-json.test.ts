import { test } from "node:test";
import assert from "node:assert/strict";
import { reportsJson, type ReportRow } from "./reports-json.ts";

const row = (over: Partial<ReportRow>): ReportRow => ({
  id: "01a2", kind: "message", reason: "harassment", details: null, excerpt: "You're useless",
  authorName: "Jordan Kim", reporterName: "Maria Lopez", status: "open", createdAt: "2026-12-10 18:00:00", aboutViewer: false, aboutStaff: false, ...over,
});

test("open reports say what, by whom and who reported it, and what staff can do", () => {
  const { open, handled } = reportsJson([row({})]);
  assert.equal(handled.length, 0);
  assert.equal(open[0].byline, "Message by Jordan Kim · reported by Maria Lopez");
  assert.equal(open[0].reasonLabel, "Bullying or harassment");
  assert.equal(open[0].urgent, false);
  assert.equal(open[0].canRemove, true);
  assert.equal(open[0].dismissLabel, "Dismiss");
});

test("a person can't be removed, only marked handled", () => {
  const [person] = reportsJson([row({ kind: "user", excerpt: null })]).open;
  assert.equal(person.canResolve, true);
  assert.equal(person.canRemove, false);
  assert.equal(person.dismissLabel, "Mark handled");
  assert.equal(person.byline, "About Jordan Kim · reported by Maria Lopez");
});

test("a report about anyone on the staff is left to BenchTalk, and a child at risk is urgent", () => {
  const [mine, coachs, familys] = reportsJson([
    row({ aboutViewer: true, aboutStaff: true, reason: "safety" }),
    row({ aboutStaff: true }),
    row({}),
  ]).open;
  assert.equal(mine.canResolve, false);
  assert.equal(mine.canRemove, false);
  assert.equal(mine.reviewNote, "This report is about you, so BenchTalk reviews it.");
  assert.equal(mine.urgent, true);
  assert.equal(mine.reasonLabel, "A child may be at risk");
  assert.equal(coachs.canResolve, false);
  assert.equal(coachs.canRemove, false);
  assert.match(coachs.reviewNote ?? "", /someone on the team's staff/);
  assert.equal(familys.canResolve, true);
  assert.equal(familys.reviewNote, null);
});

test("handled reports are one line each, apart from the open ones", () => {
  const { open, handled } = reportsJson([
    row({ id: "a" }),
    row({ id: "b", kind: "post", status: "removed", authorName: null, reason: "spam" }),
    row({ id: "c", status: "dismissed" }),
    row({ id: "d", kind: "user", status: "dismissed" }),
  ]);
  assert.deepEqual(open.map((r) => r.id), ["a"]);
  assert.deepEqual(handled.map((r) => [r.line, r.statusLabel]), [["Post: Spam or a scam", "Removed"], ["Message by Jordan Kim: Bullying or harassment", "Dismissed"], ["About Jordan Kim: Bullying or harassment", "Handled"]]);
});

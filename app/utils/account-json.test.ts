import { test } from "node:test";
import assert from "node:assert/strict";
import { cleanName, notificationsJson } from "./account-json.ts";

test("a family sees only the kinds that reach families, with the defaults", () => {
  const list = notificationsJson({}, false);
  assert.deepEqual(list.map((n) => n.kind), ["team", "chat", "replies", "reactions", "posts", "comments"]);
  const team = list.find((n) => n.kind === "team")!;
  assert.equal(team.locked, true);
  assert.equal(team.push, true);
  assert.equal(team.email, null, "Families' kinds don't come by email");
  assert.equal(list.find((n) => n.kind === "posts")!.push, false, "New posts are off by default");
});

test("staff also see the coach-only kinds, some of which can come by email", () => {
  const list = notificationsJson({}, true);
  assert.ok(list.some((n) => n.kind === "dropouts"));
  const venmo = list.find((n) => n.kind === "venmo")!;
  assert.equal(venmo.push, true);
  assert.equal(venmo.email, true);
  assert.equal(list.find((n) => n.kind === "familiesJoined")!.email, false);
});

test("saved choices override the defaults, and a locked kind stays on", () => {
  const list = notificationsJson({ chat: false, posts: true, team: false, "email:venmo": false }, true);
  assert.equal(list.find((n) => n.kind === "chat")!.push, false);
  assert.equal(list.find((n) => n.kind === "posts")!.push, true);
  assert.equal(list.find((n) => n.kind === "team")!.push, true);
  assert.equal(list.find((n) => n.kind === "venmo")!.email, false);
});

test("only listed fields go out", () => {
  for (const n of notificationsJson({}, true)) {
    assert.deepEqual(Object.keys(n).sort(), ["detail", "email", "kind", "label", "locked", "push"]);
  }
});

test("names are trimmed, and an empty one is refused", () => {
  assert.equal(cleanName("  Jordan   Kim "), "Jordan Kim");
  assert.equal(cleanName("   "), null);
});

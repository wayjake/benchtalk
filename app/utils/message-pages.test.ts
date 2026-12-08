import { test } from "node:test";
import assert from "node:assert/strict";
import { FIRST_PAGE, MAX_SHOWN, PAGE, conversationSearch, shownCount, withOlderPage } from "./message-pages.ts";

const p = (s: string) => new URLSearchParams(s);

test("shownCount starts at the first page and ignores junk", () => {
  assert.equal(shownCount(p("")), FIRST_PAGE);
  assert.equal(shownCount(p("n=abc")), FIRST_PAGE);
  assert.equal(shownCount(p("n=-5")), FIRST_PAGE);
  assert.equal(shownCount(p("n=2.5")), FIRST_PAGE);
  assert.equal(shownCount(p("n=3")), FIRST_PAGE);
  assert.equal(shownCount(p("n=40")), 40);
  assert.equal(shownCount(p("n=999999")), MAX_SHOWN);
});

test("withOlderPage adds a page and keeps the other params", () => {
  const next = withOlderPage(p("thread=x&draft=tasks"))!;
  assert.equal(next.get("n"), String(FIRST_PAGE + PAGE));
  assert.equal(next.get("thread"), "x");
  assert.equal(next.get("draft"), "tasks");
  assert.equal(withOlderPage(next)!.get("n"), String(FIRST_PAGE + 2 * PAGE));
});

test("withOlderPage stops at the most it will load", () => {
  assert.equal(withOlderPage(p(`n=${MAX_SHOWN - 3}`))!.get("n"), String(MAX_SHOWN));
  assert.equal(withOlderPage(p(`n=${MAX_SHOWN}`)), null);
});

test("conversationSearch keeps what's loaded when a thread opens or closes", () => {
  assert.equal(conversationSearch(p(""), "abc"), "?thread=abc");
  assert.equal(conversationSearch(p(""), null), "");
  assert.equal(conversationSearch(p("n=40&draft=tasks"), "abc"), "?n=40&thread=abc");
  assert.equal(conversationSearch(p("n=40&thread=abc"), null), "?n=40");
});

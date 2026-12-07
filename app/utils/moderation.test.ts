import { test } from "node:test";
import assert from "node:assert/strict";
import {
  TERMS_VERSION,
  foldText,
  hasAcceptedTerms,
  isObjectionable,
  isReportReason,
  isReportTarget,
  reportDetails,
  reportExcerpt,
} from "./moderation.ts";

test("ordinary team talk passes", () => {
  for (const text of [
    "Practice moved to Field 4",
    "Who's bringing snacks Saturday?",
    "Damn, that was a close game. Hell of a save!",
    "Scunthorpe tournament this weekend",
    "Great class today, the kids passed well",
    "Can someone grab the cones? 3 bags",
    "",
  ]) {
    assert.equal(isObjectionable(text), false, text);
  }
  assert.equal(isObjectionable(null), false);
});

test("slurs and explicit words are refused, however they're dressed up", () => {
  for (const text of ["you f@ggot", "P0RN link here", "p.o.r.n", "send nudes", "SEND   NUDES!!", "what a r3tard", "Pórn"]) {
    assert.equal(isObjectionable(text), true, text);
  }
});

test("folding reads swaps and accents", () => {
  assert.equal(foldText("Ç0@CH"), "coach");
  assert.equal(foldText("3 bags!"), "3 bags!");
});

test("report reasons and targets", () => {
  assert.equal(isReportReason("harassment"), true);
  assert.equal(isReportReason("rude"), false);
  assert.equal(isReportTarget("comment"), true);
  assert.equal(isReportTarget("team"), false);
  assert.equal(reportDetails("  "), null);
  assert.equal(reportDetails(" hi "), "hi");
  assert.equal(reportDetails("x".repeat(2000))!.length, 1000);
});

test("excerpts are one line and capped", () => {
  assert.equal(reportExcerpt("a\n\n b"), "a b");
  assert.equal(reportExcerpt(""), null);
  assert.equal(reportExcerpt("x".repeat(600))!.length, 500);
});

test("terms are accepted only at the version in force", () => {
  assert.equal(hasAcceptedTerms(TERMS_VERSION), true);
  assert.equal(hasAcceptedTerms("2020-01-01"), false);
  assert.equal(hasAcceptedTerms(null), false);
});

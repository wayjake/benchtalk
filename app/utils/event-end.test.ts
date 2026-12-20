import { test } from "node:test";
import assert from "node:assert/strict";
import { eventEnd, isOver } from "./event-end.ts";
import { nowInZone } from "./dates.ts";

const game = { type: "game" as const, date: "2026-12-19", time: "09:30", endTime: null };
const at = (time: string, date = "2026-12-19") => ({ date, time });

test("a game ends its format's length after the start", () => {
  assert.deepEqual(eventEnd(game, "7v7"), at("10:30"));
  assert.deepEqual(eventEnd(game, "9v9"), at("10:45"));
  assert.deepEqual(eventEnd(game, "11v11"), at("11:00"));
  assert.deepEqual(eventEnd(game, null), at("10:30"));
});

test("a practice ends at its own end time, else an hour in", () => {
  const practice = { type: "practice" as const, date: "2026-12-19", time: "17:00", endTime: "18:30" };
  assert.deepEqual(eventEnd(practice, "9v9"), at("18:30"));
  assert.deepEqual(eventEnd({ ...practice, endTime: null }, "9v9"), at("18:00"));
  // An end before the start is a typo: fall back to the usual length
  assert.deepEqual(eventEnd({ ...practice, endTime: "08:00" }, "9v9"), at("18:00"));
});

test("a 9:30 game is next until it ends, not all day", () => {
  assert.equal(isOver(game, "9v9", at("08:00")), false);
  assert.equal(isOver(game, "9v9", at("10:00")), false); // under way: still the next game
  assert.equal(isOver(game, "9v9", at("10:45")), true);
  assert.equal(isOver(game, "9v9", at("20:00")), true);
  assert.equal(isOver(game, "9v9", at("08:00", "2026-12-18")), false);
  assert.equal(isOver(game, "9v9", at("00:00", "2026-12-20")), true);
});

test("a late game runs past midnight", () => {
  const late = { ...game, time: "23:30" };
  assert.equal(isOver(late, "11v11", at("23:59")), false);
  assert.equal(isOver(late, "11v11", at("00:30", "2026-12-20")), false);
  assert.equal(isOver(late, "11v11", at("01:00", "2026-12-20")), true);
});

test("with no start time it's over once its day is", () => {
  const tbd = { ...game, time: null };
  assert.equal(isOver(tbd, "9v9", at("23:59")), false);
  assert.equal(isOver(tbd, "9v9", at("00:00", "2026-12-20")), true);
});

test("nowInZone reads the wall clock in the app's zone", () => {
  // 03:15 UTC on the 20th is 7:15 PM on the 19th in Los Angeles
  assert.deepEqual(nowInZone(new Date("2026-12-20T03:15:00Z")), at("19:15"));
  // Midnight is 00, not 24
  assert.deepEqual(nowInZone(new Date("2026-12-20T08:05:00Z")), at("00:05", "2026-12-20"));
});

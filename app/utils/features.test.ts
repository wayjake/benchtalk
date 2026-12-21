import { test } from "node:test";
import assert from "node:assert/strict";
import { FEATURES, catalogProblems, featuresFor, isOn, parseFeaturesOff, storeBlockers, type Feature } from "./features.ts";

const feature = (ios: Feature["ios"]): Feature => ({
  id: "feed.view", name: "Feed", area: "feed", who: "both", screens: [], web: "live", ios, android: { status: "planned" },
});

test("the catalog has no problems", () => {
  assert.deepEqual(catalogProblems(), []);
});

test("catalogProblems catches bad entries", () => {
  assert.equal(catalogProblems([feature({ status: "live" })]).length, 1, "live without since");
  assert.equal(catalogProblems([feature({ status: "never" })]).length, 1, "never without a note");
  assert.equal(catalogProblems([feature({ status: "planned" }), feature({ status: "planned" })]).length, 1, "duplicate");
});

test("a feature is on from its since version, once beta or live", () => {
  const f = feature({ status: "beta", since: "1.2.0" });
  assert.equal(isOn(f, "ios", "1.1.9"), false);
  assert.equal(isOn(f, "ios", "1.2.0"), true);
  assert.equal(isOn(f, "android", "9.0.0"), false);
  assert.equal(isOn(feature({ status: "building", since: "1.0.0" }), "ios", "2.0.0"), false);
});

test("NATIVE_FEATURES_OFF turns features off, for every platform or one", () => {
  const off = parseFeaturesOff(" feed.view , android:messages.groups,ios:tasks.family,, ", "ios");
  assert.deepEqual([...off].sort(), ["feed.view", "tasks.family"]);
  assert.equal(isOn(feature({ status: "live", since: "1.0.0" }), "ios", "1.0.0", off), false);
});

test("featuresFor lists every id", () => {
  const map = featuresFor("ios", "0.1.0");
  assert.equal(Object.keys(map).length, FEATURES.length);
  assert.equal(map["auth.email-code"], true);
  assert.equal(map["finances.payment-accounts"], false);
});

test("the config fixture the apps code against names only catalog ids", async () => {
  const { readFileSync } = await import("node:fs");
  const fixture = JSON.parse(readFileSync(new URL("../../docs/api/v1/fixtures/config.json", import.meta.url), "utf8"));
  const ids = new Set(FEATURES.map((f) => f.id));
  assert.deepEqual(Object.keys(fixture.features).filter((id) => !ids.has(id)), [], "rename in docs/api/v1/fixtures/config.json too");
});

test("the store requirements are listed, and block a platform until built", () => {
  const required = FEATURES.filter((f) => f.storeRequired).map((f) => f.id).sort();
  assert.deepEqual(required, ["account.delete", "account.legal", "account.terms", "messages.report-block"]);
  // iOS has them all: the legal links since 0.1.0 (the pages went up later), terms and report/block, account deletion
  assert.deepEqual(storeBlockers("ios").sort(), []);
  // Android has them all too: the legal links since 0.1.0, the rest since 0.2.0
  assert.deepEqual(storeBlockers("android").sort(), []);
  const built = FEATURES.map((f) => (f.storeRequired ? { ...f, ios: { status: "beta" as const, since: "0.2.0" } } : f));
  assert.deepEqual(storeBlockers("ios", built), []);
  const unbuilt = FEATURES.map((f) => (f.storeRequired && f.id !== "account.legal" ? { ...f, android: { status: "planned" as const } } : f));
  assert.deepEqual(storeBlockers("android", unbuilt).sort(), required.filter((id) => id !== "account.legal"));
});

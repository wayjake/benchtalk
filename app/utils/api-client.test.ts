import { test } from "node:test";
import assert from "node:assert/strict";
import { clientStatus, compareVersions, parseClient } from "./api-client.ts";

test("parseClient reads platform, version and build", () => {
  assert.deepEqual(parseClient("ios/1.4.0 (52)"), { platform: "ios", version: "1.4.0", build: 52 });
  assert.deepEqual(parseClient(" android/2.1 "), { platform: "android", version: "2.1", build: null });
});

test("parseClient refuses anything else", () => {
  for (const bad of [null, undefined, "", "web/1.0.0", "ios/", "ios/1.0.0.0", "ios/1.0.0-beta", "ios/1.0 (x)", "Mozilla/5.0", "ios/1.0.0 (52) extra"]) {
    assert.equal(parseClient(bad), null, String(bad));
  }
});

test("compareVersions compares numerically and pads missing parts", () => {
  assert.equal(compareVersions("1.10.0", "1.9.9"), 1);
  assert.equal(compareVersions("1.2", "1.2.0"), 0);
  assert.equal(compareVersions("0.9", "1"), -1);
});

test("clientStatus: required below minSupported, available below latest", () => {
  const policy = { minSupported: "1.2.0", latest: "1.5.0", storeUrl: null };
  const at = (version: string) => clientStatus({ platform: "ios", version, build: null }, policy);
  assert.equal(at("1.1.9"), "update_required");
  assert.equal(at("1.2.0"), "update_available");
  assert.equal(at("1.5.0"), "ok");
  assert.equal(at("1.6.0"), "ok");
});

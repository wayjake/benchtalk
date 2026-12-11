import { test } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import { apnsJwt, apnsOutcome, apnsRequest, cutBytes, isApnsToken, privateKeyPem, APNS_EXPIRY_SECONDS } from "./apns.ts";

const { privateKey, publicKey } = crypto.generateKeyPairSync("ec", { namedCurve: "P-256" });
const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();

test("the JWT is ES256 with the key id and team, signed as r||s", () => {
  const jwt = apnsJwt("ABC123DEFG", "8W22FWVP3D", pem, 1_765_000_000);
  const [h, c, s] = jwt.split(".");
  assert.deepEqual(JSON.parse(Buffer.from(h, "base64url").toString()), { alg: "ES256", kid: "ABC123DEFG" });
  assert.deepEqual(JSON.parse(Buffer.from(c, "base64url").toString()), { iss: "8W22FWVP3D", iat: 1_765_000_000 });
  const sig = Buffer.from(s, "base64url");
  assert.equal(sig.length, 64, "raw r||s is 64 bytes; DER would be about 70");
  assert.ok(crypto.verify("sha256", Buffer.from(`${h}.${c}`), { key: publicKey, dsaEncoding: "ieee-p1363" }, sig));
});

test("the key reads from base64 or a PEM with \\n escapes", () => {
  assert.equal(privateKeyPem(Buffer.from(pem).toString("base64")), pem);
  assert.equal(privateKeyPem(pem.trim().replace(/\n/g, "\\n")), pem.trim());
  assert.equal(privateKeyPem(""), null);
  assert.equal(privateKeyPem("bm90IGEga2V5"), null);
});

test("a push carries the alert, sound, url and collapse id", () => {
  const now = Date.UTC(2026, 11, 10);
  const { headers, body } = apnsRequest(
    { title: "Practice moved", body: "Sat, Dec 12: now 10:00 AM", url: "/family#practice-1", tag: "practice-1" },
    "app.benchtalk.ios",
    now,
  );
  assert.equal(headers["apns-topic"], "app.benchtalk.ios");
  assert.equal(headers["apns-push-type"], "alert");
  assert.equal(headers["apns-priority"], "10");
  assert.equal(headers["apns-collapse-id"], "practice-1");
  assert.equal(headers["apns-expiration"], String(now / 1000 + APNS_EXPIRY_SECONDS));
  assert.deepEqual(JSON.parse(body), {
    aps: { alert: { title: "Practice moved", body: "Sat, Dec 12: now 10:00 AM" }, sound: "default", "thread-id": "practice-1" },
    url: "/family#practice-1",
  });
});

test("no tag, no collapse id or thread", () => {
  const { headers, body } = apnsRequest({ title: "t", body: "b", url: "/family" }, "x", 0);
  assert.equal(headers["apns-collapse-id"], undefined);
  assert.equal(JSON.parse(body).aps["thread-id"], undefined);
});

test("a long tag is cut to 64 bytes, a long message to fit 4 KB", () => {
  const { headers, body } = apnsRequest({ title: "t", body: `"é${"x".repeat(9000)}`, url: "/family", tag: "é".repeat(40) }, "x", 0);
  assert.ok(Buffer.byteLength(headers["apns-collapse-id"]) <= 64);
  assert.equal(headers["apns-collapse-id"], "é".repeat(32));
  assert.ok(Buffer.byteLength(body) <= 4096);
  assert.ok(JSON.parse(body).aps.alert.body.endsWith("…"));
});

test("quotes and newlines that grow when escaped still fit", () => {
  const { body } = apnsRequest({ title: "t", body: "\"\n".repeat(3000), url: "/family" }, "x", 0);
  assert.ok(Buffer.byteLength(body) <= 4096);
});

test("cutting never splits a character", () => {
  assert.equal(cutBytes("aé", 2), "a");
  assert.equal(cutBytes("😀😀", 5), "😀");
  assert.equal(cutBytes("abc", 10), "abc");
});

test("Apple's answers: sent, gone, or a failure that keeps the token", () => {
  assert.equal(apnsOutcome(200, null), "sent");
  assert.equal(apnsOutcome(410, "Unregistered"), "remove");
  assert.equal(apnsOutcome(400, "BadDeviceToken"), "remove");
  assert.equal(apnsOutcome(400, "DeviceTokenNotForTopic"), "remove");
  assert.equal(apnsOutcome(400, "PayloadTooLarge"), "failed");
  assert.equal(apnsOutcome(403, "InvalidProviderToken"), "failed");
  assert.equal(apnsOutcome(429, "TooManyRequests"), "failed");
  assert.equal(apnsOutcome(503, null), "failed");
});

test("only hex tokens are taken", () => {
  assert.ok(isApnsToken("a".repeat(64)));
  assert.ok(isApnsToken("0123456789abcdef".repeat(10)));
  assert.equal(isApnsToken("A".repeat(64)), false);
  assert.equal(isApnsToken("a".repeat(63)), false);
  assert.equal(isApnsToken("<script>"), false);
});

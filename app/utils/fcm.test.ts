import { test } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import { FCM_JWT_SECONDS, FCM_SCOPE, FCM_TTL_SECONDS, GOOGLE_TOKEN_URL, fcmMessage, fcmOutcome, fcmReason, fcmSendUrl, googleJwt, isFcmToken, parseServiceAccount, tokenRequestBody } from "./fcm.ts";

const { privateKey, publicKey } = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });
const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
const keyFile = { type: "service_account", project_id: "benchtalk-test", client_email: "push@benchtalk-test.iam.gserviceaccount.com", private_key: pem };

test("the service account reads from base64 or raw JSON, with \\n escapes in the key", () => {
  const want = { projectId: "benchtalk-test", clientEmail: keyFile.client_email, privateKey: pem };
  assert.deepEqual(parseServiceAccount(Buffer.from(JSON.stringify(keyFile)).toString("base64")), want);
  assert.deepEqual(parseServiceAccount(JSON.stringify(keyFile)), want);
  const escaped = JSON.stringify({ ...keyFile, private_key: pem.replace(/\n/g, "\\n") });
  assert.equal(parseServiceAccount(escaped)?.privateKey, pem);
  assert.equal(parseServiceAccount(""), null);
  assert.equal(parseServiceAccount("bm90IGpzb24="), null);
  assert.equal(parseServiceAccount(JSON.stringify({ ...keyFile, client_email: "" })), null);
  assert.equal(parseServiceAccount(JSON.stringify({ ...keyFile, private_key: "nope" })), null);
});

test("the JWT is RS256 for the messaging scope, an hour long, and verifies", () => {
  const account = parseServiceAccount(JSON.stringify(keyFile))!;
  const jwt = googleJwt(account, 1_765_000_000);
  const [h, c, s] = jwt.split(".");
  assert.deepEqual(JSON.parse(Buffer.from(h, "base64url").toString()), { alg: "RS256", typ: "JWT" });
  assert.deepEqual(JSON.parse(Buffer.from(c, "base64url").toString()), {
    iss: keyFile.client_email,
    scope: FCM_SCOPE,
    aud: GOOGLE_TOKEN_URL,
    iat: 1_765_000_000,
    exp: 1_765_000_000 + FCM_JWT_SECONDS,
  });
  assert.ok(crypto.verify("sha256", Buffer.from(`${h}.${c}`), publicKey, Buffer.from(s, "base64url")));
  assert.equal(new URLSearchParams(tokenRequestBody(jwt)).get("assertion"), jwt);
  assert.equal(new URLSearchParams(tokenRequestBody(jwt)).get("grant_type"), "urn:ietf:params:oauth:grant-type:jwt-bearer");
});

test("a push is data-only at high priority, with the url and tag, and no collapse key", () => {
  assert.equal(fcmSendUrl("benchtalk-test"), "https://fcm.googleapis.com/v1/projects/benchtalk-test/messages:send");
  const body = JSON.parse(fcmMessage("tok", { title: "Practice moved", body: "Sat, Dec 12: now 10:00 AM", url: "/family#practice-1", tag: "practice-1" }));
  assert.deepEqual(body, {
    message: {
      token: "tok",
      data: { title: "Practice moved", body: "Sat, Dec 12: now 10:00 AM", url: "/family#practice-1", tag: "practice-1" },
      android: { priority: "HIGH", ttl: `${FCM_TTL_SECONDS}s` },
    },
  });
  assert.ok(!("notification" in body.message), "the app builds the notification itself");
  const untagged = JSON.parse(fcmMessage("tok", { title: "Hi", body: "There", url: "/family" }));
  assert.deepEqual(untagged.message.data, { title: "Hi", body: "There", url: "/family" });
  assert.equal(untagged.message.android.collapse_key, undefined);
});

test("a long message is cut to fit 4 KB, with an ellipsis", () => {
  const long = "é".repeat(5000);
  const body = fcmMessage("tok", { title: "Coach", body: long, url: "/family/messages/x" });
  assert.ok(Buffer.byteLength(body) <= 4000);
  const text = JSON.parse(body).message.data.body as string;
  assert.ok(text.endsWith("…"));
  assert.ok(text.length > 1000);
});

test("Google's answers: sent, remove the token, or a failure to log", () => {
  const err = (status: string, errorCode?: string, message = "") =>
    JSON.stringify({ error: { status, message, details: errorCode ? [{ "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", errorCode }] : [] } });
  assert.equal(fcmOutcome(200, '{"name":"projects/x/messages/1"}'), "sent");
  assert.equal(fcmOutcome(404, err("NOT_FOUND", "UNREGISTERED")), "remove");
  assert.equal(fcmOutcome(400, err("INVALID_ARGUMENT", "INVALID_ARGUMENT", "The registration token is not a valid FCM registration token")), "remove");
  assert.equal(fcmOutcome(403, err("PERMISSION_DENIED", "SENDER_ID_MISMATCH")), "remove");
  assert.equal(fcmOutcome(400, err("INVALID_ARGUMENT", "INVALID_ARGUMENT", "Invalid value at 'message.android.ttl'")), "failed");
  assert.equal(fcmOutcome(401, err("UNAUTHENTICATED", "THIRD_PARTY_AUTH_ERROR")), "failed");
  assert.equal(fcmOutcome(429, err("RESOURCE_EXHAUSTED", "QUOTA_EXCEEDED")), "failed");
  assert.equal(fcmOutcome(503, "Service Unavailable"), "failed");
  assert.equal(fcmReason(err("NOT_FOUND", "UNREGISTERED")), "UNREGISTERED");
  assert.equal(fcmReason(err("UNAVAILABLE")), "UNAVAILABLE");
  assert.equal(fcmReason("<html>oops</html>"), "<html>oops</html>");
});

test("only Firebase registration tokens are stored", () => {
  assert.ok(isFcmToken("cQ3x1kR2Tqe7Zr9b0aB1cD:APA91bH" + "x".repeat(140)));
  assert.ok(!isFcmToken("short"));
  assert.ok(!isFcmToken("has spaces in it which are not allowed here"));
  assert.ok(!isFcmToken("a".repeat(5000)));
});

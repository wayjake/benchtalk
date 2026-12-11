import crypto from "node:crypto";

// Apple Push Notification service: the rules, pure and unit tested
// (apns.test.ts). Sending is apns.server.ts. How it works:
// - Each request is an HTTP/2 POST to /3/device/<token> on the token's host:
//   sandbox for apps built by Xcode, production for TestFlight and the App Store.
// - It's signed with a JWT (ES256) made from the team's .p8 key. Apple wants
//   the same JWT reused for up to an hour, not one per request.
// - The payload is the web push's { title, body, url, tag }: the alert for
//   iOS to show, url for the app to open when it's tapped.

export type ApnsEnvironment = "sandbox" | "production";

export const APNS_HOSTS: Record<ApnsEnvironment, string> = {
  sandbox: "https://api.sandbox.push.apple.com",
  production: "https://api.push.apple.com",
};

export type ApnsPush = { title: string; body: string; url: string; tag?: string };

/** Apple refuses payloads over 4 KB */
const MAX_PAYLOAD_BYTES = 4096;
/** apns-collapse-id and thread-id may be at most 64 bytes */
const MAX_ID_BYTES = 64;
/** How long Apple keeps trying a phone that's off, like the web push's TTL */
export const APNS_EXPIRY_SECONDS = 60 * 60 * 24;
/** Apple accepts a JWT for an hour; renew well before that */
export const APNS_JWT_SECONDS = 50 * 60;

const bytes = (s: string) => Buffer.byteLength(s, "utf8");

/** Cut to at most `max` UTF-8 bytes without splitting a character */
export function cutBytes(s: string, max: number): string {
  if (bytes(s) <= max) return s;
  let out = "";
  for (const ch of s) {
    if (bytes(out + ch) > max) break;
    out += ch;
  }
  return out;
}

/**
 * The .p8 key from an env var. Vercel and .env hold it base64-encoded (one
 * line, no quoting trouble); a PEM pasted with "\n" escapes works too.
 */
export function privateKeyPem(value: string): string | null {
  const v = value.trim();
  if (!v) return null;
  if (v.includes("BEGIN PRIVATE KEY")) return v.replace(/\\n/g, "\n");
  const decoded = Buffer.from(v, "base64").toString("utf8");
  return decoded.includes("BEGIN PRIVATE KEY") ? decoded : null;
}

const b64url = (b: Buffer | string) => Buffer.from(b).toString("base64url");

/** The provider token: an ES256 JWT, signature in the raw r||s form JWTs use (DER is refused) */
export function apnsJwt(keyId: string, teamId: string, keyPem: string, issuedAt: number): string {
  const header = b64url(JSON.stringify({ alg: "ES256", kid: keyId }));
  const claims = b64url(JSON.stringify({ iss: teamId, iat: issuedAt }));
  const signature = crypto.sign("sha256", Buffer.from(`${header}.${claims}`), { key: keyPem, dsaEncoding: "ieee-p1363" });
  return `${header}.${claims}.${b64url(signature)}`;
}

/** Headers (besides authorization) and JSON body for one push */
export function apnsRequest(push: ApnsPush, topic: string, now: number) {
  const headers: Record<string, string> = {
    "apns-topic": topic,
    "apns-push-type": "alert",
    "apns-priority": "10",
    "apns-expiration": String(Math.floor(now / 1000) + APNS_EXPIRY_SECONDS),
  };
  const tag = push.tag ? cutBytes(push.tag, MAX_ID_BYTES) : "";
  // Like the web's tag: a newer notification with the same id replaces the old one
  if (tag) headers["apns-collapse-id"] = tag;

  const build = (body: string) =>
    JSON.stringify({
      aps: {
        alert: { title: push.title, body },
        sound: "default",
        ...(tag ? { "thread-id": tag } : {}),
      },
      url: push.url,
    });

  // A long message is cut with an ellipsis to fit. JSON escaping can make the
  // body bigger than the text, so cut until it fits.
  let text = push.body;
  let body = build(text);
  while (bytes(body) > MAX_PAYLOAD_BYTES && text) {
    text = cutBytes(text, Math.max(0, bytes(text) - (bytes(body) - MAX_PAYLOAD_BYTES) - 3));
    body = build(`${text}…`);
  }
  return { headers, body };
}

export type ApnsOutcome = "sent" | "remove" | "failed";

/**
 * What Apple's answer means for the token. 200: delivered to Apple. 410
 * Unregistered: the app was deleted or turned push off. BadDeviceToken: the
 * token isn't for this host (a sandbox token sent to production, or the
 * reverse) or was never valid. DeviceTokenNotForTopic: another app's token.
 * Those three are removed; anything else (bad key, throttling, Apple down)
 * is a failure to log, and the token stays.
 */
export function apnsOutcome(status: number, reason: string | null): ApnsOutcome {
  if (status === 200) return "sent";
  if (status === 410) return "remove";
  if (status === 400 && (reason === "BadDeviceToken" || reason === "DeviceTokenNotForTopic")) return "remove";
  return "failed";
}

/** A device token as iOS gives it, hex. Anything else is refused before it's stored. */
export const isApnsToken = (token: string) => /^[0-9a-f]{64,200}$/.test(token);

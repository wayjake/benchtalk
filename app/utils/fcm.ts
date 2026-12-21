import crypto from "node:crypto";

// Firebase Cloud Messaging (HTTP v1) for the Android app: the rules, pure and
// unit tested (fcm.test.ts). Sending is fcm.server.ts. How it works:
// - Each push is a POST to /v1/projects/<project>/messages:send with an OAuth2
//   access token. The token comes from Google for a JWT (RS256) signed with
//   the Firebase service account's private key, and lasts an hour.
// - Pushes are data-only (no `notification` block), sent at high priority, so
//   Android always hands them to the app's FirebaseMessagingService, in the
//   foreground or not. The app builds the notification itself, opens `url`
//   when it's tapped and refreshes its badges. Every data value is a string.

export type FcmPush = { title: string; body: string; url: string; tag?: string };

export type ServiceAccount = { projectId: string; clientEmail: string; privateKey: string };

export const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
export const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
/** How long Google keeps trying a phone that's off, like APNs and the web push */
export const FCM_TTL_SECONDS = 60 * 60 * 24;
/** Google accepts a JWT assertion for at most an hour */
export const FCM_JWT_SECONDS = 60 * 60;
/** FCM refuses messages over 4 KB */
const MAX_DATA_BYTES = 4000;
/**
 * Notification tags: keep them short. The tag goes in the data, where the app
 * uses it to replace an older notification; it isn't a collapse key, since
 * Google keeps at most four of those per phone and every conversation has one.
 */
const MAX_TAG_CHARS = 64;

export const fcmSendUrl = (projectId: string) => `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/messages:send`;

const bytes = (s: string) => Buffer.byteLength(s, "utf8");
const b64url = (b: Buffer | string) => Buffer.from(b).toString("base64url");

/**
 * The service account from FCM_SERVICE_ACCOUNT: the JSON key file
 * base64-encoded (one line, no quoting trouble), or the JSON itself.
 */
export function parseServiceAccount(value: string): ServiceAccount | null {
  const v = value.trim();
  if (!v) return null;
  let text = v;
  if (!v.startsWith("{")) {
    text = Buffer.from(v, "base64").toString("utf8");
    if (!text.trim().startsWith("{")) return null;
  }
  try {
    const json = JSON.parse(text);
    const projectId = typeof json.project_id === "string" ? json.project_id.trim() : "";
    const clientEmail = typeof json.client_email === "string" ? json.client_email.trim() : "";
    const privateKey = typeof json.private_key === "string" ? json.private_key.replace(/\\n/g, "\n") : "";
    if (!projectId || !clientEmail || !privateKey.includes("PRIVATE KEY")) return null;
    return { projectId, clientEmail, privateKey };
  } catch {
    return null;
  }
}

/** The assertion traded for an access token: RS256, signed with the service account's key */
export function googleJwt(account: ServiceAccount, issuedAt: number): string {
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(
    JSON.stringify({ iss: account.clientEmail, scope: FCM_SCOPE, aud: GOOGLE_TOKEN_URL, iat: issuedAt, exp: issuedAt + FCM_JWT_SECONDS })
  );
  const signature = crypto.sign("sha256", Buffer.from(`${header}.${claims}`), account.privateKey);
  return `${header}.${claims}.${b64url(signature)}`;
}

/** The form body that trades the JWT for an access token */
export function tokenRequestBody(jwt: string): string {
  return new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }).toString();
}

/** Cut to at most `max` UTF-8 bytes without splitting a character */
function cutBytes(s: string, max: number): string {
  if (bytes(s) <= max) return s;
  let out = "";
  for (const ch of s) {
    if (bytes(out + ch) > max) break;
    out += ch;
  }
  return out;
}

/** The JSON body for one push to one device */
export function fcmMessage(token: string, push: FcmPush): string {
  const tag = push.tag ? push.tag.slice(0, MAX_TAG_CHARS) : "";
  const build = (body: string) =>
    JSON.stringify({
      message: {
        token,
        data: { title: push.title, body, url: push.url, ...(tag ? { tag } : {}) },
        android: { priority: "HIGH", ttl: `${FCM_TTL_SECONDS}s` },
      },
    });

  // A long message is cut with an ellipsis to fit, as on APNs
  let text = push.body;
  let body = build(text);
  while (bytes(body) > MAX_DATA_BYTES && text) {
    text = cutBytes(text, Math.max(0, bytes(text) - (bytes(body) - MAX_DATA_BYTES) - 3));
    body = build(`${text}…`);
  }
  return body;
}

export type FcmOutcome = "sent" | "remove" | "failed";

/**
 * Google's error status from a failed send's body
 * ({ error: { status, details: [{ errorCode }] } }), the FCM errorCode first.
 */
export function fcmReason(body: string): string | null {
  try {
    const error = JSON.parse(body)?.error;
    if (!error) return null;
    const details: unknown[] = Array.isArray(error.details) ? error.details : [];
    const code = details.map((d) => (d as { errorCode?: unknown })?.errorCode).find((c) => typeof c === "string") as string | undefined;
    return code ?? (typeof error.status === "string" ? error.status : null) ?? (typeof error.message === "string" ? error.message.slice(0, 200) : null);
  } catch {
    return body.slice(0, 200) || null;
  }
}

/**
 * What Google's answer means for the token. 200: delivered to Google. 404
 * UNREGISTERED: the app was uninstalled or the token was replaced. 400
 * INVALID_ARGUMENT about the token: it was never valid. 403
 * SENDER_ID_MISMATCH: another Firebase project's token. Those are removed;
 * anything else (bad key, quota, Google down) is a failure to log, and the
 * token stays.
 */
export function fcmOutcome(status: number, body: string): FcmOutcome {
  if (status === 200) return "sent";
  const reason = fcmReason(body);
  if (status === 404 || reason === "UNREGISTERED") return "remove";
  if (status === 403 && reason === "SENDER_ID_MISMATCH") return "remove";
  if (status === 400 && /registration token/i.test(body)) return "remove";
  return "failed";
}

/** A registration token as Firebase gives it. Anything else is refused before it's stored. */
export const isFcmToken = (token: string) => /^[A-Za-z0-9_:-]{20,4096}$/.test(token);

import { FCM_JWT_SECONDS, fcmMessage, fcmOutcome, fcmReason, fcmSendUrl, GOOGLE_TOKEN_URL, googleJwt, parseServiceAccount, tokenRequestBody, type FcmOutcome, type FcmPush, type ServiceAccount } from "~/utils/fcm";

// Sends pushes to the Android app through Firebase Cloud Messaging (rules in
// utils/fcm.ts). Nothing is sent unless FCM_SERVICE_ACCOUNT is set: the
// Firebase service account's JSON key, base64-encoded. Production only on
// Vercel, like APNS_*: preview reads the production database, so a key there
// could push real phones from a test.

let cached: { raw: string; account: ServiceAccount | null } | null = null;

function config(): ServiceAccount | null {
  const raw = process.env.FCM_SERVICE_ACCOUNT ?? "";
  if (cached?.raw !== raw) cached = { raw, account: parseServiceAccount(raw) };
  return cached.account;
}

export const isFcmConfigured = () => config() !== null;

// Google's access token lasts an hour. It lives as long as the server
// instance and is renewed five minutes before it runs out.
let access: { value: string; expiresAt: number; clientEmail: string } | null = null;

async function accessToken(account: ServiceAccount, now: number): Promise<string | { error: string; status: number | null }> {
  if (access && access.clientEmail === account.clientEmail && now < access.expiresAt - 5 * 60_000) return access.value;
  let res: Response;
  try {
    res = await fetch(GOOGLE_TOKEN_URL, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: tokenRequestBody(googleJwt(account, Math.floor(now / 1000))),
      signal: AbortSignal.timeout(5_000),
    });
  } catch (error) {
    return { error: (error as Error).message, status: null };
  }
  const text = await res.text();
  if (!res.ok) return { error: `Google sign-in failed: ${text.slice(0, 200)}`, status: res.status };
  try {
    const json = JSON.parse(text) as { access_token?: string; expires_in?: number };
    if (!json.access_token) return { error: "Google sign-in gave no token", status: res.status };
    access = { value: json.access_token, expiresAt: now + (json.expires_in ?? FCM_JWT_SECONDS) * 1000, clientEmail: account.clientEmail };
    return access.value;
  } catch {
    return { error: "Google sign-in answer unreadable", status: res.status };
  }
}

export type FcmResult = { outcome: FcmOutcome; status: number | null; reason: string | null };

/** One push to one device. Never throws: the outcome says what to do with the token. */
export async function sendFcm(deviceToken: string, push: FcmPush): Promise<FcmResult> {
  const account = config();
  if (!account) return { outcome: "failed", status: null, reason: "FCM isn't set up" };
  const token = await accessToken(account, Date.now());
  if (typeof token !== "string") return { outcome: "failed", status: token.status, reason: token.error };
  let res: Response;
  try {
    res = await fetch(fcmSendUrl(account.projectId), {
      method: "POST",
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: fcmMessage(deviceToken, push),
      signal: AbortSignal.timeout(5_000),
    });
  } catch (error) {
    return { outcome: "failed", status: null, reason: (error as Error).message };
  }
  const text = await res.text();
  // Google turned the access token down: get a new one next time
  if (res.status === 401) access = null;
  return { outcome: fcmOutcome(res.status, text), status: res.status, reason: res.ok ? null : fcmReason(text) };
}

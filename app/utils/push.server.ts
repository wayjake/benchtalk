import { sendNotification, WebPushError } from "web-push";
import { apiSessions, db, devicePushTokens, pushSubscriptions, users } from "~/db";
import { and, eq, gt, inArray, isNull, type SQL } from "drizzle-orm";
import { isApnsConfigured, sendApns } from "~/utils/apns.server";
import { isFcmConfigured, sendFcm } from "~/utils/fcm.server";
import type { ApnsEnvironment } from "~/utils/apns";
import { isSwitchable, isSwitchableKind, parseNotifyPrefs, prefKey, wantsNotification, type NotifyChannel, type NotifyKind, type NotifyPrefs } from "~/utils/notify";

// Web Push with VAPID. Nothing is sent unless VAPID_PUBLIC_KEY,
// VAPID_PRIVATE_KEY and VAPID_SUBJECT are set (generate a pair with
// `npx web-push generate-vapid-keys`). The public key reaches the browser
// through loaders, so rotating keys needs no rebuild, but every existing
// subscription stops working and people have to turn notifications on again.

export function vapidPublicKey() {
  return process.env.VAPID_PUBLIC_KEY || null;
}

export function isPushConfigured() {
  return Boolean(process.env.VAPID_PUBLIC_KEY && process.env.VAPID_PRIVATE_KEY && process.env.VAPID_SUBJECT);
}

export type PushPayload = {
  title: string;
  body: string;
  url: string; // Same-site path to open when the notification is tapped
  tag?: string; // Notifications with the same tag replace each other
};

export async function saveSubscription(
  userId: string,
  sub: { endpoint: string; keys: { p256dh: string; auth: string } },
  userAgent: string | null
) {
  // An endpoint belongs to one browser. If someone else signs in on it, it moves to them.
  await db
    .insert(pushSubscriptions)
    .values({ userId, endpoint: sub.endpoint, p256dh: sub.keys.p256dh, auth: sub.keys.auth, userAgent })
    .onConflictDoUpdate({
      target: pushSubscriptions.endpoint,
      set: { userId, p256dh: sub.keys.p256dh, auth: sub.keys.auth, userAgent },
    });
}

export async function deleteSubscription(endpoint: string) {
  await db.delete(pushSubscriptions).where(eq(pushSubscriptions.endpoint, endpoint));
}

export async function getNotifyPrefs(userId: string): Promise<NotifyPrefs> {
  const [row] = await db.select({ prefs: users.notifyPrefs }).from(users).where(eq(users.id, userId)).limit(1);
  return parseNotifyPrefs(row?.prefs);
}

export async function setNotifyPref(userId: string, kind: NotifyKind, on: boolean, channel: NotifyChannel = "push") {
  if (!isSwitchable(kind, channel)) throw new Error("That kind of notification can't be turned off");
  const prefs = { ...(await getNotifyPrefs(userId)), [prefKey(kind, channel)]: on };
  await db.update(users).set({ notifyPrefs: JSON.stringify(prefs) }).where(eq(users.id, userId));
  return prefs;
}

// What happened to each device a push went to. Push services answer with an
// HTTP status: 201 accepted, 404/410 the subscription is gone (deleted here),
// 403 usually means it was made with a different VAPID public key.
export type PushResult = {
  sent: number;
  failed: { service: string; status: number | null; reason: string }[];
  removed: number;
};

const pushService = (endpoint: string) => {
  try {
    const host = new URL(endpoint).host;
    if (host.includes("googleapis")) return "Google (Chrome)";
    if (host.includes("apple")) return "Apple";
    if (host.includes("mozilla")) return "Mozilla (Firefox)";
    if (host.includes("windows") || host.includes("microsoft")) return "Microsoft (Edge)";
    return host;
  } catch {
    return "the push service";
  }
};

async function deliver(subs: (typeof pushSubscriptions.$inferSelect)[], payload: PushPayload): Promise<PushResult> {
  const result: PushResult = { sent: 0, failed: [], removed: 0 };
  if (subs.length === 0) return result;
  const body = JSON.stringify(payload);
  const options = {
    TTL: 60 * 60 * 24,
    urgency: "normal" as const,
    vapidDetails: {
      subject: process.env.VAPID_SUBJECT!,
      publicKey: process.env.VAPID_PUBLIC_KEY!,
      privateKey: process.env.VAPID_PRIVATE_KEY!,
    },
  };

  const gone: string[] = [];
  await Promise.allSettled(
    subs.map(async (sub) => {
      try {
        await sendNotification({ endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } }, body, options);
        result.sent++;
      } catch (error) {
        const status = error instanceof WebPushError ? error.statusCode : null;
        const reason = (error instanceof WebPushError && error.body?.trim()) || (error as Error).message;
        // 404/410: the browser unsubscribed or the subscription expired
        if (status === 404 || status === 410) gone.push(sub.endpoint);
        else console.error(`Push failed (${pushService(sub.endpoint)}, ${status ?? "no status"}):`, reason);
        result.failed.push({ service: pushService(sub.endpoint), status, reason: reason.slice(0, 300) });
      }
    })
  );

  if (gone.length > 0) {
    await db.delete(pushSubscriptions).where(inArray(pushSubscriptions.endpoint, gone));
    result.removed = gone.length;
  }
  return result;
}

// --- The native apps' tokens (device_push_tokens) ---------------------------

/** Saves this app install's token for the signed-in device. A token someone else had moves to them. */
export async function saveDeviceToken(userId: string, sessionId: string, platform: string, token: string, environment: ApnsEnvironment) {
  const now = new Date().toISOString();
  await db
    .insert(devicePushTokens)
    .values({ userId, sessionId, platform, token, environment, updatedAt: now })
    .onConflictDoUpdate({ target: devicePushTokens.token, set: { userId, sessionId, platform, environment, updatedAt: now } });
}

/** Forgets a token, only if it's this person's (turning push off, or signing out) */
export async function deleteDeviceToken(userId: string, token: string) {
  await db.delete(devicePushTokens).where(and(eq(devicePushTokens.userId, userId), eq(devicePushTokens.token, token)));
}

export async function deleteSessionTokens(sessionId: string) {
  await db.delete(devicePushTokens).where(eq(devicePushTokens.sessionId, sessionId));
}

/** Whether this server can push to the apps on that platform (its key is set) */
export const canPushApp = (platform: string) => (platform === "android" ? isFcmConfigured() : platform === "ios" ? isApnsConfigured() : false);

// Tokens whose sign-in is still live: Sign out, a password reset or an expired
// session stop pushes to that phone here, whatever is left in the table.
async function liveDeviceTokens(where: SQL) {
  return db
    .select({ token: devicePushTokens.token, environment: devicePushTokens.environment, platform: devicePushTokens.platform })
    .from(devicePushTokens)
    .innerJoin(apiSessions, eq(devicePushTokens.sessionId, apiSessions.id))
    .where(and(where, isNull(apiSessions.revokedAt), gt(apiSessions.expiresAt, new Date().toISOString())));
}

/**
 * Of these people, the ones with an app install whose sign-in is still live
 * and whose platform this server can push to (they'd get an app push). An
 * Android token while FCM isn't set up, or an iOS one without APNs, doesn't count.
 */
export async function usersWithLiveDevice(userIds: string[]) {
  const platforms = (["ios", "android"] as const).filter(canPushApp);
  if (userIds.length === 0 || platforms.length === 0) return new Set<string>();
  const rows = await db
    .selectDistinct({ userId: devicePushTokens.userId })
    .from(devicePushTokens)
    .innerJoin(apiSessions, eq(devicePushTokens.sessionId, apiSessions.id))
    .where(
      and(
        inArray(devicePushTokens.userId, userIds),
        inArray(devicePushTokens.platform, platforms),
        isNull(apiSessions.revokedAt),
        gt(apiSessions.expiresAt, new Date().toISOString())
      )
    );
  return new Set(rows.map((r) => r.userId));
}

async function deliverToDevices(devices: { token: string; environment: string; platform: string }[], payload: PushPayload): Promise<PushResult> {
  const result: PushResult = { sent: 0, failed: [], removed: 0 };
  const gone: string[] = [];
  const apns = isApnsConfigured();
  const fcm = isFcmConfigured();
  await Promise.allSettled(
    devices.map(async (d) => {
      // iOS through Apple, Android through Google, each only when its key is set
      const r =
        d.platform === "ios" && apns
          ? await sendApns(d.token, d.environment === "sandbox" ? "sandbox" : "production", payload)
          : d.platform === "android" && fcm
            ? await sendFcm(d.token, payload)
            : null;
      if (!r) return;
      const service = d.platform === "android" ? "Google (BenchTalk app)" : "Apple (BenchTalk app)";
      if (r.outcome === "sent") result.sent++;
      else {
        if (r.outcome === "remove") gone.push(d.token);
        else console.error(`Push failed (${service}, ${r.status ?? "no status"}):`, r.reason);
        result.failed.push({ service, status: r.status, reason: (r.reason ?? "").slice(0, 300) });
      }
    })
  );
  if (gone.length > 0) {
    await db.delete(devicePushTokens).where(inArray(devicePushTokens.token, gone));
    result.removed = gone.length;
  }
  return result;
}

const merge = (a: PushResult, b: PushResult): PushResult => ({ sent: a.sent + b.sent, failed: [...a.failed, ...b.failed], removed: a.removed + b.removed });

// Sends to every device of every user given who wants this kind of
// notification (see utils/notify.ts): their browsers (Web Push) and their
// phones with the app (APNs for iOS, FCM for Android), each only when its keys are set. Awaited by
// callers on purpose: on serverless hosts work left running after the
// response may never finish. Failures are logged and returned, never thrown,
// so a push problem can't break the action.
export async function sendPush(userIds: string[], kind: NotifyKind, payload: PushPayload): Promise<PushResult> {
  const none: PushResult = { sent: 0, failed: [], removed: 0 };
  let ids = [...new Set(userIds)];
  const web = isPushConfigured();
  const apps = isApnsConfigured() || isFcmConfigured();
  if (ids.length === 0 || (!web && !apps)) return none;

  if (isSwitchableKind(kind)) {
    const rows = await db.select({ id: users.id, prefs: users.notifyPrefs }).from(users).where(inArray(users.id, ids));
    const wanted = new Set(rows.filter((r) => wantsNotification(parseNotifyPrefs(r.prefs), kind)).map((r) => r.id));
    ids = ids.filter((id) => wanted.has(id));
    if (ids.length === 0) return none;
  }

  const [webResult, appResult] = await Promise.all([
    web ? db.select().from(pushSubscriptions).where(inArray(pushSubscriptions.userId, ids)).then((subs) => deliver(subs, payload)) : none,
    apps ? liveDeviceTokens(inArray(devicePushTokens.userId, ids)).then((devices) => deliverToDevices(devices, payload)) : none,
  ]);
  return merge(webResult, appResult);
}

/** "Send a test" from the app: only to this signed-in device, with what Apple or Google said. Null when it has no token. */
export async function sendDeviceTestPush(sessionId: string, payload: PushPayload) {
  const devices = await liveDeviceTokens(eq(devicePushTokens.sessionId, sessionId));
  if (devices.length === 0) return null;
  return deliverToDevices(devices, payload);
}

// "Send a test" from one device: only to that device, if it's registered to
// this account, with what the push service said
export async function sendTestPush(userId: string, endpoint: string, payload: PushPayload) {
  const subs = await db
    .select()
    .from(pushSubscriptions)
    .where(and(eq(pushSubscriptions.userId, userId), eq(pushSubscriptions.endpoint, endpoint)));
  if (subs.length === 0) return null;
  return deliver(subs, payload);
}

// Who is calling the versioned API (/api/v1), and whether their app is still
// supported. Pure, unit tested (api-client.test.ts), shared by the routes and
// the parity catalog. The contract the apps code against is docs/api/v1/.
//
// Every native request names its app in one header, sent from the first build
// on, because a client that never sent it can't be told to update later:
//
//   BenchTalk-Client: ios/1.4.0 (52)
//
// platform / marketing version (build number, optional). The server answers
// with BenchTalk-API-Version, and refuses an app older than the platform's
// minSupported with 426 and error code `upgrade_required`; the app then shows
// its update screen. /api/v1/config still answers it, so the app can learn
// where to update.

export const CLIENT_HEADER = "BenchTalk-Client";
export const API_VERSION_HEADER = "BenchTalk-API-Version";

/** The API version these routes serve. A breaking change makes /api/v2 beside it. */
export const API_VERSION = 1;

export type Platform = "ios" | "android";
export const PLATFORMS: readonly Platform[] = ["ios", "android"];

export type Client = { platform: Platform; version: string; build: number | null };

export type ClientPolicy = {
  /** Older apps get 426 upgrade_required on every call but /config */
  minSupported: string;
  /** The newest release; older ones get status update_available */
  latest: string;
  /** Where the update screen sends them; null until the app is listed */
  storeUrl: string | null;
};

// Raise minSupported only when the old app would break or do harm; it locks
// everyone on an older build out until they update.
export const CLIENT_POLICIES: Record<Platform, ClientPolicy> = {
  ios: { minSupported: "0.1.0", latest: "0.1.0", storeUrl: null },
  android: { minSupported: "0.1.0", latest: "0.1.0", storeUrl: null },
};

const VERSION = /^\d{1,4}(\.\d{1,4}){0,2}$/;
const HEADER = /^(ios|android)\/(\d{1,4}(?:\.\d{1,4}){0,2})(?:\s+\((\d{1,9})\))?$/;

export function isVersion(value: string) {
  return VERSION.test(value);
}

/** The client from a BenchTalk-Client header, or null when it's missing or malformed */
export function parseClient(header: string | null | undefined): Client | null {
  const m = header?.trim().match(HEADER);
  if (!m) return null;
  return { platform: m[1] as Platform, version: m[2], build: m[3] ? Number(m[3]) : null };
}

/** -1, 0 or 1, comparing "1.2" and "1.2.0" as equal. Both must pass isVersion. */
export function compareVersions(a: string, b: string): -1 | 0 | 1 {
  const pa = a.split(".").map(Number);
  const pb = b.split(".").map(Number);
  for (let i = 0; i < 3; i++) {
    const x = pa[i] ?? 0;
    const y = pb[i] ?? 0;
    if (x !== y) return x < y ? -1 : 1;
  }
  return 0;
}

export type ClientStatus = "ok" | "update_available" | "update_required";

export function clientStatus(client: Client, policy: ClientPolicy = CLIENT_POLICIES[client.platform]): ClientStatus {
  if (compareVersions(client.version, policy.minSupported) < 0) return "update_required";
  if (compareVersions(client.version, policy.latest) < 0) return "update_available";
  return "ok";
}

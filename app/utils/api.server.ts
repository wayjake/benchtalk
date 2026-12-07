import crypto from "node:crypto";
import { and, eq, gt, isNull, lt, sql } from "drizzle-orm";
import type { z } from "zod";
import { apiSessions, db, loginFailures, users } from "~/db";
import {
  API_VERSION,
  API_VERSION_HEADER,
  CLIENT_HEADER,
  CLIENT_POLICIES,
  clientStatus,
  parseClient,
  type Client,
} from "~/utils/api-client";
import { errorFields, logEvent } from "~/utils/log.server";

// The versioned JSON API the native apps call (/api/v1/*). Contract and rules:
// docs/api/v1/README.md. Differences from the web routes:
// - Every route goes through apiRoute: it requires the BenchTalk-Client
//   header, refuses apps below the platform's minSupported (426), answers
//   errors as { error: { code, message } } and never redirects.
// - Sign-in is a bearer token per device (api_sessions), not the cookie.
//   requireApiUser answers 401 JSON; getUser would redirect to /user/login,
//   which an app can't follow.

export type ApiErrorCode =
  | "client_required"
  | "upgrade_required"
  | "bad_request"
  | "unauthorized"
  | "invalid_credentials"
  | "code_invalid"
  | "too_many_attempts"
  | "not_found"
  | "method_not_allowed"
  | "server_error";

export function apiError(status: number, code: ApiErrorCode, message: string, extra: Record<string, unknown> = {}) {
  return Response.json({ error: { code, message, ...extra } }, { status });
}

export type ApiContext = { request: Request; params: Record<string, string | undefined>; client: Client };

type Options = {
  /** Answer apps below minSupported too. Only /config, so the update screen can learn where to send them. */
  allowOutdated?: boolean;
};

/** Wraps a v1 loader or action: client check, JSON errors, version header, one log line per call */
export function apiRoute(name: string, handler: (ctx: ApiContext) => Promise<Response>, options: Options = {}) {
  return async ({ request, params }: { request: Request; params: Record<string, string | undefined> }) => {
    const start = performance.now();
    const client = parseClient(request.headers.get(CLIENT_HEADER));
    let response: Response;
    try {
      if (!client) {
        response = apiError(400, "client_required", `Send the ${CLIENT_HEADER} header, like "ios/1.0.0 (1)".`);
      } else if (!options.allowOutdated && clientStatus(client) === "update_required") {
        response = apiError(426, "upgrade_required", "This version of BenchTalk is too old. Update the app to keep going.", {
          storeUrl: CLIENT_POLICIES[client.platform].storeUrl,
        });
      } else {
        response = await handler({ request, params, client });
      }
    } catch (error) {
      if (error instanceof Response) {
        response = error.headers.get("Content-Type")?.includes("application/json")
          ? error
          : apiError(error.status, error.status === 404 ? "not_found" : "bad_request", error.statusText || "That didn't work.");
      } else {
        logEvent(`api.v1.${name}.error`, { platform: client?.platform, app_version: client?.version, ...errorFields(error) }, "error");
        response = apiError(500, "server_error", "Something went wrong. Try again.");
      }
    }
    response.headers.set(API_VERSION_HEADER, String(API_VERSION));
    response.headers.set("Cache-Control", "no-store");
    logEvent(`api.v1.${name}`, {
      status: response.status,
      platform: client?.platform,
      app_version: client?.version,
      ms: Math.round(performance.now() - start),
    });
    return response;
  };
}

/** For a route that only takes POST: its loader answers GET with this */
export const postOnly = (name: string) => apiRoute(name, async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

/** The JSON body checked against `schema`, or a 400 thrown */
export async function readBody<T extends z.ZodTypeAny>(request: Request, schema: T): Promise<z.infer<T>> {
  const parsed = schema.safeParse(await request.json().catch(() => null));
  if (!parsed.success) throw apiError(400, "bad_request", "That request is missing something or has a wrong value.");
  return parsed.data;
}

// --- Bearer tokens -----------------------------------------------------------

const TOKEN_DAYS = 90;
// lastUsedAt (and the sliding expiry) is written at most this often, so most calls don't write
const TOUCH_EVERY_MS = 60 * 60 * 1000;

const hashToken = (token: string) => crypto.createHash("sha256").update(token).digest("hex");
const daysFromNow = (days: number) => new Date(Date.now() + days * 86_400_000).toISOString();

export type ApiUser = { id: string; email: string; name: string | null };

export async function issueToken(userId: string, client: Client, deviceName: string | null) {
  const token = `bt1_${crypto.randomBytes(32).toString("base64url")}`;
  const expiresAt = daysFromNow(TOKEN_DAYS);
  await db.insert(apiSessions).values({
    userId,
    tokenHash: hashToken(token),
    platform: client.platform,
    appVersion: client.version,
    appBuild: client.build,
    apiVersion: API_VERSION,
    deviceName: deviceName?.slice(0, 100) || null,
    expiresAt,
  });
  return { token, expiresAt };
}

function bearer(request: Request) {
  const m = request.headers.get("Authorization")?.match(/^Bearer\s+(bt1_[A-Za-z0-9_-]{20,100})$/);
  return m ? m[1] : null;
}

/** The signed-in user for this token, or a 401 thrown. Keeps the device's app version and expiry fresh. */
export async function requireApiUser(request: Request, client: Client): Promise<ApiUser & { sessionId: string }> {
  const token = bearer(request);
  const unauthorized = apiError(401, "unauthorized", "Sign in again.");
  if (!token) throw unauthorized;

  const now = new Date();
  const [row] = await db
    .select({
      sessionId: apiSessions.id,
      lastUsedAt: apiSessions.lastUsedAt,
      appVersion: apiSessions.appVersion,
      appBuild: apiSessions.appBuild,
      id: users.id,
      email: users.email,
      name: users.name,
    })
    .from(apiSessions)
    .innerJoin(users, eq(apiSessions.userId, users.id))
    .where(and(eq(apiSessions.tokenHash, hashToken(token)), isNull(apiSessions.revokedAt), gt(apiSessions.expiresAt, now.toISOString())))
    .limit(1);
  if (!row) throw unauthorized;

  // CURRENT_TIMESTAMP is "YYYY-MM-DD HH:MM:SS" in UTC; ISO strings parse as is
  const last = Date.parse(row.lastUsedAt.includes("T") ? row.lastUsedAt : `${row.lastUsedAt.replace(" ", "T")}Z`);
  const changed = row.appVersion !== client.version || row.appBuild !== client.build;
  if (changed || !(now.getTime() - last < TOUCH_EVERY_MS)) {
    await db
      .update(apiSessions)
      .set({
        lastUsedAt: now.toISOString(),
        expiresAt: daysFromNow(TOKEN_DAYS),
        platform: client.platform,
        appVersion: client.version,
        appBuild: client.build,
        apiVersion: API_VERSION,
      })
      .where(eq(apiSessions.id, row.sessionId));
  }
  return { sessionId: row.sessionId, id: row.id, email: row.email, name: row.name };
}

export async function revokeSession(sessionId: string) {
  await db.update(apiSessions).set({ revokedAt: new Date().toISOString() }).where(eq(apiSessions.id, sessionId));
}

// --- Password guessing ---------------------------------------------------------

const FAILURE_WINDOW_MS = 15 * 60 * 1000;
const MAX_FAILURES = 10;

/** True when this email has had too many wrong passwords lately */
export async function passwordLocked(emailRef: string) {
  const since = new Date(Date.now() - FAILURE_WINDOW_MS).toISOString();
  const [{ n }] = await db
    .select({ n: sql<number>`count(*)` })
    .from(loginFailures)
    .where(and(eq(loginFailures.emailRef, emailRef), gt(loginFailures.createdAt, since)));
  return n >= MAX_FAILURES;
}

export async function recordPasswordFailure(emailRef: string) {
  const now = Date.now();
  await db.insert(loginFailures).values({ emailRef, createdAt: new Date(now).toISOString() });
  await db.delete(loginFailures).where(lt(loginFailures.createdAt, new Date(now - FAILURE_WINDOW_MS).toISOString()));
}

export async function clearPasswordFailures(emailRef: string) {
  await db.delete(loginFailures).where(eq(loginFailures.emailRef, emailRef));
}

export const userJson = (u: ApiUser) => ({ id: u.id, email: u.email, name: u.name });

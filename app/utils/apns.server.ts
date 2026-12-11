import http2 from "node:http2";
import { APNS_HOSTS, APNS_JWT_SECONDS, apnsJwt, apnsOutcome, apnsRequest, privateKeyPem, type ApnsEnvironment, type ApnsOutcome, type ApnsPush } from "~/utils/apns";

// Sends pushes to the iOS app through Apple (rules in utils/apns.ts). Nothing
// is sent unless APNS_KEY_ID, APNS_TEAM_ID and APNS_KEY (the .p8 file,
// base64-encoded) are set. APNS_BUNDLE_ID defaults to app.benchtalk.ios.
// Production only on Vercel: preview reads the production database, so a key
// there could push real phones from a test.

type Config = { keyId: string; teamId: string; keyPem: string; topic: string };

function config(): Config | null {
  const keyId = process.env.APNS_KEY_ID?.trim();
  const teamId = process.env.APNS_TEAM_ID?.trim();
  const keyPem = privateKeyPem(process.env.APNS_KEY ?? "");
  if (!keyId || !teamId || !keyPem) return null;
  return { keyId, teamId, keyPem, topic: process.env.APNS_BUNDLE_ID?.trim() || "app.benchtalk.ios" };
}

export const isApnsConfigured = () => config() !== null;

// Apple wants one JWT reused for up to an hour (it throttles new ones), and
// one connection kept open per host. Both live as long as the server instance.
let jwt: { value: string; at: number; keyId: string } | null = null;
const sessions = new Map<ApnsEnvironment, http2.ClientHttp2Session>();

function token(c: Config, now: number) {
  if (!jwt || jwt.keyId !== c.keyId || now - jwt.at > APNS_JWT_SECONDS * 1000) {
    const iat = Math.floor(now / 1000);
    jwt = { value: apnsJwt(c.keyId, c.teamId, c.keyPem, iat), at: iat * 1000, keyId: c.keyId };
  }
  return jwt.value;
}

/** Closes and forgets a host's connection, so the next push opens a fresh one */
function drop(env: ApnsEnvironment) {
  const s = sessions.get(env);
  sessions.delete(env);
  if (s && !s.destroyed) s.destroy();
}

function session(env: ApnsEnvironment) {
  const open = sessions.get(env);
  if (open && !open.closed && !open.destroyed) return open;
  const s = http2.connect(APNS_HOSTS[env]);
  const forget = () => {
    if (sessions.get(env) === s) sessions.delete(env);
  };
  s.on("error", forget);
  s.on("close", forget);
  s.on("goaway", forget);
  // Don't keep a serverless instance (or a test) alive just for this connection
  s.unref();
  sessions.set(env, s);
  return s;
}

export type ApnsResult = { outcome: ApnsOutcome; status: number | null; reason: string | null };

function post(env: ApnsEnvironment, deviceToken: string, headers: Record<string, string>, body: string): Promise<ApnsResult> {
  return new Promise((resolve) => {
    let settled = false;
    const done = (r: ApnsResult) => {
      if (!settled) {
        settled = true;
        resolve(r);
      }
    };
    let req: http2.ClientHttp2Stream;
    try {
      req = session(env).request({ ":method": "POST", ":path": `/3/device/${deviceToken}`, ...headers });
    } catch (error) {
      done({ outcome: "failed", status: null, reason: (error as Error).message });
      return;
    }
    // Apple answers in well under a second; a slow answer means a dead connection
    req.setTimeout(5_000, () => {
      req.close(http2.constants.NGHTTP2_CANCEL);
      done({ outcome: "failed", status: null, reason: "Timed out" });
    });
    let status: number | null = null;
    let data = "";
    req.on("response", (h) => {
      status = Number(h[":status"]);
    });
    req.setEncoding("utf8");
    req.on("data", (chunk: string) => {
      data += chunk;
    });
    req.on("end", () => {
      let reason: string | null = null;
      try {
        reason = data ? (JSON.parse(data).reason ?? null) : null;
      } catch {
        reason = data.slice(0, 200) || null;
      }
      done({ outcome: apnsOutcome(status ?? 0, reason), status, reason });
    });
    req.on("error", (error) => done({ outcome: "failed", status, reason: error.message }));
    req.end(body);
  });
}

/**
 * One push to one device. Never throws: the outcome says what to do with the
 * token. A server instance can wake with a connection Apple already closed,
 * so a push that got no answer at all drops the connection and is sent once
 * more on a fresh one.
 */
export async function sendApns(deviceToken: string, environment: ApnsEnvironment, push: ApnsPush): Promise<ApnsResult> {
  const c = config();
  if (!c) return { outcome: "failed", status: null, reason: "APNs isn't set up" };
  const now = Date.now();
  const { headers, body } = apnsRequest(push, c.topic, now);
  const send = () => post(environment, deviceToken, { ...headers, authorization: `bearer ${token(c, now)}` }, body);
  let result = await send();
  if (result.status === null) {
    drop(environment);
    result = await send();
    if (result.status === null) drop(environment);
  }
  // Apple turned the JWT down: make a new one next time
  if (result.reason === "ExpiredProviderToken" || result.reason === "InvalidProviderToken") jwt = null;
  return result;
}

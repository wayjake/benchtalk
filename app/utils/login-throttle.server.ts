import { and, eq, gt, lt, sql } from "drizzle-orm";
import { db, loginFailures } from "~/db";
import { refOf } from "~/utils/log.server";

// One limit on password guessing for every way in: the web sign-in form and the
// apps' /api/v1/auth/password share it, so trying both doesn't double the
// guesses. Ten wrong passwords for one email in 15 minutes lock that email out
// of password sign-in until the oldest one is 15 minutes old. Emailed codes and
// reset links still work, so a locked-out person always has a way in. Rows are
// keyed by refOf(email), never the email itself.

export const FAILURE_WINDOW_MS = 15 * 60 * 1000;
export const MAX_FAILURES = 10;
export const LOCKED_MESSAGE = "Too many wrong passwords. Try again in 15 minutes.";

const keyFor = (email: string) => refOf(email.trim().toLowerCase())!;

/** True when this email has had too many wrong passwords lately */
export async function passwordLocked(email: string) {
  const since = new Date(Date.now() - FAILURE_WINDOW_MS).toISOString();
  const [{ n }] = await db
    .select({ n: sql<number>`count(*)` })
    .from(loginFailures)
    .where(and(eq(loginFailures.emailRef, keyFor(email)), gt(loginFailures.createdAt, since)));
  return n >= MAX_FAILURES;
}

export async function recordPasswordFailure(email: string) {
  const now = Date.now();
  await db.insert(loginFailures).values({ emailRef: keyFor(email), createdAt: new Date(now).toISOString() });
  await db.delete(loginFailures).where(lt(loginFailures.createdAt, new Date(now - FAILURE_WINDOW_MS).toISOString()));
}

/** After a right password, or a password reset */
export async function clearPasswordFailures(email: string) {
  await db.delete(loginFailures).where(eq(loginFailures.emailRef, keyFor(email)));
}

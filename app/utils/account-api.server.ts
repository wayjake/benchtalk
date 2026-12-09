import { eq, sql } from "drizzle-orm";
import { db, teams, users } from "~/db";
import { canAccessTeam } from "~/utils/team-access.server";
import { parseNotifyPrefs } from "~/utils/notify";
import { notificationsJson, cleanName } from "~/utils/account-json";
import { calendarLinks, getOrCreateCalendarToken } from "~/utils/calendar-feed.server";

// The person's own settings, shared by the web's Settings pages and the apps
// (GET /api/v1/account and friends). Team settings are elsewhere.

/** Saves a new name. Returns an error to show, or null when saved. */
export async function saveName(userId: string, raw: string): Promise<string | null> {
  const name = cleanName(raw);
  if (!name) return "Your name can't be empty";
  await db.update(users).set({ name, updatedAt: sql`CURRENT_TIMESTAMP` }).where(eq(users.id, userId));
  return null;
}

/** Whether they're on any team's staff, so they see the coach-only kinds of notification (as `audience` does on the web). */
async function isStaffAnywhere(userId: string) {
  return (await db.select({ id: teams.id }).from(teams).where(canAccessTeam(userId)).limit(1)).length > 0;
}

/** GET /api/v1/account: name, email, each kind of notification with their choices, and their calendar feed links. */
export async function accountJson(request: Request, userId: string) {
  const [user] = await db
    .select({ name: users.name, email: users.email, notifyPrefs: users.notifyPrefs })
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);
  return {
    name: user?.name ?? null,
    email: user?.email ?? "",
    notifications: notificationsJson(parseNotifyPrefs(user?.notifyPrefs), await isStaffAnywhere(userId)),
    calendar: calendarLinks(request, await getOrCreateCalendarToken(userId)),
  };
}

// Shared by the v1 Announcements routes (api.v1.teams.announcements*.ts):
// who's asking, on which team, and the announcement they mean.
import { and, eq } from "drizzle-orm";
import { z } from "zod";
import { announcements, db, users } from "~/db";
import { apiError, requireApiStaff, requireApiUser } from "~/utils/api.server";
import type { Client } from "~/utils/api-client";
import { isEmailConfigured } from "~/utils/email.server";
import { parseId } from "~/utils/ids";
import { teamKindOf, teamWords } from "~/utils/team-words";
import { ASKS, MAX_BODY, MAX_SUBJECT, type Ask } from "~/utils/announcements";

/** An announcement for Send a test: who it's for only changes the preview's words, so nobody picked is fine */
export const Draft = z.object({
  subject: z.string().trim().min(1).max(MAX_SUBJECT),
  body: z.string().trim().min(1).max(MAX_BODY),
  ask: z.enum(ASKS as [Ask, ...Ask[]]),
  /** From GET .../announcements/new: every family's email is "everyone", which also posts it in the team chat */
  familyEmails: z.array(z.string().max(320)).max(500),
});

/** An announcement to send: to at least one family */
export const Send = Draft.extend({ familyEmails: z.array(z.string().max(320)).min(1).max(500) });

/** A staff member of the team in the path, with their whole user row (sending needs their own address) */
export async function requireAnnouncer(request: Request, client: Client, teamIdParam: string | undefined) {
  const apiUser = await requireApiUser(request, client);
  const { team } = await requireApiStaff(apiUser.id, teamIdParam);
  const [user] = await db.select().from(users).where(eq(users.id, apiUser.id)).limit(1);
  if (!user) throw apiError(401, "unauthorized", "Sign in again.");
  const w = teamWords(teamKindOf(team.kind));
  return { user, team, words: { family: w.family, families: w.families } };
}

/** Everything here emails, so say so before trying */
export function requireEmail() {
  if (!isEmailConfigured()) throw apiError(503, "server_error", "Email isn't set up on this server, so announcements can't be sent.");
}

/**
 * One of this team's announcements that this person sent: reminders and a
 * second try go out from the sender's address, and replies land in their
 * private threads. 404 when it isn't the team's, 403 when someone else sent it.
 */
export async function requireOwnAnnouncement(teamId: string, userId: string, idParam: string | undefined) {
  const id = parseId(idParam);
  const [row] = id
    ? await db.select({ id: announcements.id, sentBy: announcements.sentBy }).from(announcements).where(and(eq(announcements.id, id), eq(announcements.teamId, teamId))).limit(1)
    : [];
  if (!row) throw apiError(404, "not_found", "That announcement isn't there.");
  if (row.sentBy !== userId) throw apiError(403, "forbidden", "Only whoever sent it can do that: it goes out from their address.");
  return row.id;
}

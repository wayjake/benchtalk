// "Emails to sort": email that came in for no clear family, which a staff
// member moves into their own thread with the right family, or ignores. The
// web's Messages index and /api/v1/teams/:teamId/emails-to-sort both go
// through here, so the rules stay in one place.
import { eq } from "drizzle-orm";
import { db, users } from "~/db";
import { familyLabel } from "~/utils/announcements.server";
import { assignUnmatched, dismissUnmatched, listUnmatched } from "~/utils/inbound-email.server";
import { listFamilies } from "~/utils/parent-invites.server";
import { teamKindById } from "~/utils/team-access.server";
import { teamWords, type TeamKind } from "~/utils/team-words";
import type { FamilyChoice } from "~/utils/sorting-json";

type Sorter = { id: string; role: string };

/** The account's role, which decides whether it also sees email that matched no team (admins) */
export async function sorterFor(userId: string): Promise<Sorter> {
  const [row] = await db.select({ role: users.role }).from(users).where(eq(users.id, userId)).limit(1);
  return { id: userId, role: row?.role ?? "" };
}

/** Every family on the team with an email, to move an email to */
export async function sortableFamilies(teamId: string, kind: TeamKind): Promise<FamilyChoice[]> {
  return (await listFamilies(null, teamId)).map((f) => ({ email: f.email, label: familyLabel(f, kind) }));
}

export async function emailsToSort(sorter: Sorter, teamId: string) {
  const kind = await teamKindById(teamId);
  const [emails, families] = await Promise.all([listUnmatched(sorter, teamId), sortableFamilies(teamId, kind)]);
  return { kind, emails, families };
}

/**
 * Moves an email into this staff member's own private thread with the family
 * (whoever sorts it answers it). The family must be on the team. 404 when it's
 * gone: sorted or ignored already, or not one this person can see.
 */
export async function sortEmail(
  sorter: Sorter,
  teamId: string,
  inboundId: string | null,
  familyEmail: string
): Promise<{ conversationId: string } | { error: string; status: 400 | 404 }> {
  const email = familyEmail.trim().toLowerCase();
  const family = (await listFamilies(null, teamId)).find((f) => f.email === email);
  if (!family) return { error: `That ${teamWords(await teamKindById(teamId)).family} isn't on this team`, status: 400 };
  const conversation = await assignUnmatched(sorter, teamId, inboundId, family.email);
  if (!conversation) return { error: "That email is already sorted", status: 404 };
  return { conversationId: conversation.id };
}

/** Leaves it out of the list for good. False when it's gone already. */
export async function ignoreEmail(sorter: Sorter, teamId: string, inboundId: string | null) {
  return dismissUnmatched(sorter, teamId, inboundId);
}

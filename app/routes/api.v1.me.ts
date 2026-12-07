import { and, asc, eq } from "drizzle-orm";
import { db, teams, users } from "~/db";
import { activeTeams, canAccessTeam } from "~/utils/team-access.server";
import { getKids } from "~/utils/family.server";
import { apiRoute, requireApiUser, userJson } from "~/utils/api.server";
import { TERMS_VERSION, hasAcceptedTerms } from "~/utils/moderation";

// GET /api/v1/me: who is signed in and where they belong. `staff` is every
// team they coach that isn't archived (owner or team_members), `family` every
// current kid (guests past their last day and rows the team's kind doesn't
// count are left out by getKids). The app picks its coach or family side
// from these, never from users.role.
export const loader = apiRoute("me", async ({ request, client }) => {
  const user = await requireApiUser(request, client);

  const staff = await db
    .select({ id: teams.id, code: teams.code, name: teams.name, kind: teams.kind, format: teams.format, ageGroup: teams.ageGroup, season: teams.season, coachId: teams.coachId })
    .from(teams)
    .where(and(canAccessTeam(user.id), activeTeams()))
    .orderBy(asc(teams.name));
  const kids = await getKids(user.id);
  const [{ termsAccepted }] = await db.select({ termsAccepted: users.termsAccepted }).from(users).where(eq(users.id, user.id)).limit(1);

  return Response.json({
    user: userJson(user),
    // Added 2026-12-07: ask before the first post when accepted is false (POST /api/v1/terms)
    terms: { version: TERMS_VERSION, accepted: hasAcceptedTerms(termsAccepted) },
    staff: staff.map(({ coachId, ...t }) => ({ ...t, isOwner: coachId === user.id })),
    family: kids.map((k) => ({
      playerId: k.playerId,
      name: k.name,
      jerseyNumber: k.jerseyNumber,
      teamId: k.teamId,
      teamCode: k.teamCode,
      teamName: k.teamName,
      teamKind: k.teamKind,
      guestUntil: k.guestUntil,
    })),
  });
});

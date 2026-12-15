import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { getTeamOverview } from "~/utils/team-overview.server";
import { teamHomeJson } from "~/utils/team-overview";
import { teamWords, teamKindOf } from "~/utils/team-words";
import { eq } from "drizzle-orm";
import { db, users } from "~/db";

// GET /api/v1/teams/:teamId/home -> 200 the team's Home for staff
// (schedule.overview): the next game with its lineup and RSVPs, the next two
// weeks, the roster, and Needs you for this staff member. 404 for anyone not
// on the team's staff, families included.
export const loader = apiRoute("teams.home", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  // Admins also see emails that matched no team (countUnmatched)
  const [{ role }] = await db.select({ role: users.role }).from(users).where(eq(users.id, user.id)).limit(1);
  const words = teamWords(teamKindOf(team.kind));
  return Response.json({
    team: { id: team.id, code: team.code, name: team.name, kind: teamKindOf(team.kind) },
    words: { family: words.family, families: words.families },
    ...teamHomeJson(await getTeamOverview(team.id, { id: user.id, role }), words, team.code),
  });
});

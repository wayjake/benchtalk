import type { Route } from "./+types/team.player.remove";
import { data } from "react-router";
import { getUser } from "~/utils/auth.server";
import { canAccessTeam } from "~/utils/team-access.server";
import { db, teams } from "~/db";
import { eq, and } from "drizzle-orm";
import { teamIdFromCode } from "~/utils/team-access.server";
import { parseId } from "~/utils/ids";
import { removePlayer } from "~/utils/roster.server";

// Remove a player from the Roster (removePlayer in roster.server.ts, which the
// apps' DELETE /api/v1/teams/:teamId/players/:playerId calls too)
export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const teamId = (await teamIdFromCode(params.teamCode));
  const formData = await request.formData();
  const playerId = parseId(formData.get("playerId")) ?? ""; // Not an id: no player found, 404 below

  const [team] = await db
    .select({ id: teams.id })
    .from(teams)
    .where(and(eq(teams.id, teamId), canAccessTeam(user.id)))
    .limit(1);
  if (!team) return data({ success: false, error: "Team not found" }, { status: 404 });

  const result = await removePlayer(teamId, playerId);
  if ("error" in result) return data({ success: false, error: result.error }, { status: result.status === 409 ? 400 : result.status });
  return data({ success: true, message: `${result.removed} has been removed from the team` });
}

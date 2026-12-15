import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { getTeamSchedule } from "~/utils/team-schedule.server";
import { teamScheduleJson } from "~/utils/team-schedule";

// GET /api/v1/teams/:teamId/schedule -> 200 the staff Schedule: games and
// practices from today on with who's coming, their jobs and expenses, the
// tournaments not over yet, and past games. The web's Schedule (team.games.tsx)
// loads the same (team-schedule.server.ts). 404 for anyone not on the team's staff.
export const loader = apiRoute("teams.schedule", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(teamScheduleJson(await getTeamSchedule(team), team.code));
});

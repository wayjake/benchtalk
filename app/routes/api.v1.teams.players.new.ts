import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { playerForm } from "~/utils/roster-api.server";

// GET /api/v1/teams/:teamId/players/new -> 200 { player: null, adult,
//   positionGroups, suggestedGuestUntil, today, words }
// The Add player form's choices: the positions of the team's format, the
// guest's suggested last day, and on an adult team the contact fields.
export const loader = apiRoute("teams.players.new", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(await playerForm(request, team, null));
});

import { apiError, apiRoute, postOnly, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { parseId } from "~/utils/ids";
import { playerForm } from "~/utils/roster-api.server";
import { endGuestNow } from "~/utils/roster.server";

// POST /api/v1/teams/:teamId/players/:playerId/end-guest -> 200 the Edit player
// form as it is now. As the web's End guest access now: yesterday becomes the
// guest's last day, so they move to Past guests today. 400 when they aren't a
// current guest; 404 when the player isn't on the team.
export const loader = postOnly("teams.players.end-guest");

export const action = apiRoute("teams.players.end-guest", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const playerId = parseId(params.playerId);
  const ended = playerId ? await endGuestNow(team.id, playerId) : "missing";
  if (ended === "missing") return apiError(404, "not_found", "That player isn't on this team");
  if (ended === "not-guest") return apiError(400, "bad_request", "They aren't a current guest.");
  return Response.json(await playerForm(request, team, playerId));
});

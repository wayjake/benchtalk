import { apiError, apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { todayISO } from "~/utils/dates";
import { parseId } from "~/utils/ids";
import { playerForm, readPlayerInput } from "~/utils/roster-api.server";
import { rosterPlayerJson } from "~/utils/roster-json";
import { findRosterPlayer, removePlayer, savePlayer } from "~/utils/roster.server";

const missing = () => apiError(404, "not_found", "That player isn't on this team");

// GET /api/v1/teams/:teamId/players/:playerId -> 200 the Edit player form
// (as GET .../players/new, with `player` filled in). Staff only (404 otherwise).
export const loader = apiRoute("teams.players.player", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const playerId = parseId(params.playerId);
  const form = playerId ? await playerForm(request, team, playerId) : null;
  return form ? Response.json(form) : missing();
});

// PUT /api/v1/teams/:teamId/players/:playerId (the body of POST .../players)
//   -> 200 { player }, its roster row. `photoUrl` left out keeps the photo,
//   null removes it; `contacts` left out keeps an adult player's.
// DELETE /api/v1/teams/:teamId/players/:playerId -> 204. 409 with the reason
//   when they can't be removed (money history or saved lineups).
export const action = apiRoute("teams.players.player.save", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const playerId = parseId(params.playerId);
  const current = playerId ? await findRosterPlayer(team.id, playerId) : null;
  if (!playerId || !current) return missing();

  if (request.method === "DELETE") {
    const result = await removePlayer(team.id, playerId);
    if ("error" in result) return apiError(result.status, result.status === 409 ? "conflict" : result.status === 404 ? "not_found" : "server_error", result.error);
    return new Response(null, { status: 204 });
  }
  if (request.method !== "PUT") return apiError(405, "method_not_allowed", "Use PUT or DELETE.");

  const result = await savePlayer(team, playerId, await readPlayerInput(request, team, current));
  if ("missing" in result) return missing();
  if ("error" in result) return apiError(400, "bad_request", result.error, { field: result.field ?? null });
  const saved = await findRosterPlayer(team.id, playerId);
  if (!saved) return missing();
  return Response.json({ player: rosterPlayerJson(saved, todayISO(), new URL(request.url).origin) });
});

import { apiError, apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { todayISO } from "~/utils/dates";
import { readPlayerInput } from "~/utils/roster-api.server";
import { rosterJson, rosterPlayerJson } from "~/utils/roster-json";
import { findRosterPlayer, listRoster, savePlayer } from "~/utils/roster.server";
import { teamPath } from "~/utils/team-path";

// GET /api/v1/teams/:teamId/players -> 200 { players, pastGuests, importPath, words }
// The staff Roster, as the web's: current players by name, then past guests
// (their last day is over). Importing from a file stays on the web
// (`importPath`). Staff only (404 otherwise).
export const loader = apiRoute("teams.players", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(
    rosterJson(await listRoster(team.id), {
      today: todayISO(),
      origin: new URL(request.url).origin,
      adult: team.kind === "adult",
      importPath: teamPath(team.code, "roster"),
    })
  );
});

// POST /api/v1/teams/:teamId/players { name, jerseyNumber?, description?,
//   positions?, photoUrl?, guestUntil?, contacts? } -> 201 { player, familyPath }
// Adds a player, as the web's Add player. `familyPath` is the web's Edit family
// page for a youth guest (whose family is usually invited at once), else null.
// 400 { error: { field } } names what to fix.
export const action = apiRoute("teams.players.create", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const result = await savePlayer(team, null, await readPlayerInput(request, team, null));
  if ("error" in result) return apiError(400, "bad_request", result.error, { field: result.field ?? null });
  if ("missing" in result) return apiError(404, "not_found", "That player isn't on this team");
  const player = await findRosterPlayer(team.id, result.playerId);
  if (!player) return apiError(500, "server_error", "The player was added, but couldn't be read back. Reload the roster.");
  const familyPath = result.guestUntil && team.kind !== "adult" ? teamPath(team.code, `families/edit?playerId=${player.id}`) : null;
  return Response.json({ player: rosterPlayerJson(player, todayISO(), new URL(request.url).origin), familyPath }, { status: 201 });
});

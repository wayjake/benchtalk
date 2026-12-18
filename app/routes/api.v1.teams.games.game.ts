import { apiError, apiRoute } from "~/utils/api.server";
import { readGameBody, requireGame } from "~/utils/schedule-edit-api.server";
import { editGameForm, findGame, updateGame } from "~/utils/schedule-edit.server";

// GET   /api/v1/teams/:teamId/games/:gameId -> 200 the game form with its values
// PATCH /api/v1/teams/:teamId/games/:gameId { ...the new game's fields, notifyFamilies? } -> 200 the game form
// Edits a game, as the web's Edit game: the lineup planner's formations stay.
// Families hear about it only with notifyFamilies, and never about a cancelled
// game. Games aren't deleted. 404 when the game isn't this team's.
export const loader = apiRoute("teams.game", async (ctx) => {
  const { team, game } = await requireGame(ctx);
  return Response.json(await editGameForm(team, game));
});

export const action = apiRoute("teams.game.update", async (ctx) => {
  if (ctx.request.method !== "PATCH") return apiError(405, "method_not_allowed", "Use PATCH.");
  const { user, team, game } = await requireGame(ctx);
  const result = await updateGame(team, user, game, await readGameBody(ctx.request));
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json(await editGameForm(team, (await findGame(team.id, game.id))!));
});

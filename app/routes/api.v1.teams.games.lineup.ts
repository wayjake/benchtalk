import { apiError, apiRoute } from "~/utils/api.server";
import { applyLineupEdit, lineupFormat, lineupPage } from "~/utils/lineup-edit.server";
import { readLineupEdit } from "~/utils/lineup-json";
import { findGame } from "~/utils/schedule-edit.server";
import { requireGame } from "~/utils/schedule-edit-api.server";

// GET  /api/v1/teams/:teamId/games/:gameId/lineup -> 200 the lineup planner
// POST /api/v1/teams/:teamId/games/:gameId/lineup { action, ... } -> 200 the planner as it is now
//   (with `shareUrl` set after "share"). 400 with a message for an edit that
//   can't be made, 404 for a game or player not on this team.
// The web's planner (team.games.game.lineup.tsx) makes the same writes
// through lineup-edit.server.ts. Contract: docs/api/v1/README.md.
export const loader = apiRoute("teams.game.lineup", async (ctx) => {
  const { team, game } = await requireGame(ctx);
  return Response.json(await lineupPage(team, game, new URL(ctx.request.url).origin));
});

export const action = apiRoute("teams.game.lineup.edit", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, team, game } = await requireGame(ctx);
  let body: unknown;
  try {
    body = await ctx.request.json();
  } catch {
    return apiError(400, "bad_request", "Send JSON.");
  }
  const edit = readLineupEdit(body, lineupFormat(team.format));
  if ("error" in edit) return apiError(400, "bad_request", edit.error);
  const origin = new URL(ctx.request.url).origin;
  const result = await applyLineupEdit(team, game, user.id, edit, origin);
  if ("error" in result && result.error) return apiError(result.status === 404 ? 404 : 400, result.status === 404 ? "not_found" : "bad_request", result.error);
  // A formation change is in the game's notes, so read the game again
  const fresh = (await findGame(team.id, game.id)) ?? game;
  return Response.json(await lineupPage(team, fresh, origin));
});

import { apiError, apiRoute } from "~/utils/api.server";
import { readGameBody, requireScheduleStaff } from "~/utils/schedule-edit-api.server";
import { createGame } from "~/utils/schedule-edit.server";

// POST /api/v1/teams/:teamId/games { opponent, date, time?, homeAway, field?,
// familyNotes?, coachNotes?, arriveMinutes?, tournamentId? } -> 201 { id }
// Adds a game, as the web's Schedule game form: families on the app get a
// push. A refusal (no opponent, no date, a game outside its tournament's days)
// is 400 with the form's message. Staff only (404 otherwise). The form's
// choices: GET /teams/:teamId/games/new.
export const loader = apiRoute("teams.games", async () => apiError(405, "method_not_allowed", "Use POST."));

export const action = apiRoute("teams.games.create", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { team } = await requireScheduleStaff(ctx);
  const result = await createGame(team, await readGameBody(ctx.request));
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json({ id: result.game.id }, { status: 201 });
});

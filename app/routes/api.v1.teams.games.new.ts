import { apiRoute } from "~/utils/api.server";
import { parseId } from "~/utils/ids";
import { requireScheduleStaff } from "~/utils/schedule-edit-api.server";
import { newGameForm } from "~/utils/schedule-edit.server";

// GET /api/v1/teams/:teamId/games/new?tournament=<id> -> 200 the game form
// (gameFormJson in schedule-forms.ts): the Arrive choices with the team's
// default first, the tournaments not over yet, and, from a tournament's page,
// that tournament and its first day already picked. Staff only.
export const loader = apiRoute("teams.games.new", async (ctx) => {
  const { team } = await requireScheduleStaff(ctx);
  return Response.json(await newGameForm(team, parseId(new URL(ctx.request.url).searchParams.get("tournament"))));
});

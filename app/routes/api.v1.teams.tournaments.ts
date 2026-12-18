import { apiError, apiRoute } from "~/utils/api.server";
import { readTournamentBody, requireScheduleStaff } from "~/utils/schedule-edit-api.server";
import { readTournamentForm } from "~/utils/tournaments";
import { createTournament } from "~/utils/tournaments.server";

// POST /api/v1/teams/:teamId/tournaments { name, startDate, endDate?, location?, notes? } -> 201 { id }
// Adds a tournament, as the web's Add tournament: one event over its days
// (up to 14), its games added next. Nobody is notified. A refusal is 400 with
// the form's message. Staff only.
export const loader = apiRoute("teams.tournaments", async () => apiError(405, "method_not_allowed", "Use POST."));

export const action = apiRoute("teams.tournaments.create", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, team } = await requireScheduleStaff(ctx);
  const parsed = readTournamentForm(await readTournamentBody(ctx.request));
  if ("error" in parsed) return apiError(400, "bad_request", parsed.error);
  const t = await createTournament(team.id, parsed.values, user.id);
  return Response.json({ id: t.id }, { status: 201 });
});

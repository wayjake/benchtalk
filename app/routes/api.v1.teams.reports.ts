import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { listReports } from "~/utils/moderation.server";
import { reportsJson } from "~/utils/reports-json";

// GET /api/v1/teams/:teamId/reports -> 200 { open, handled, words }
// The staff Reports page, as the web's (listReports): what people on the
// team reported, open ones newest first, then the last 30 handled. A report
// about anyone on the staff is listed without its buttons (BenchTalk reviews those).
// 404 for anyone not on the team's staff.
export const loader = apiRoute("teams.reports", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(reportsJson(await listReports(team.id, user.id)));
});

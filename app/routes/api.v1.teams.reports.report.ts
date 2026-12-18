import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { parseId } from "~/utils/ids";
import { listReports, resolveReport } from "~/utils/moderation.server";
import { reportsJson } from "~/utils/reports-json";

// POST /api/v1/teams/:teamId/reports/:reportId { "action": "remove" | "dismiss" }
//   -> 200 { open, handled, words }, the Reports page as it is now
// As the web's Remove it and Dismiss (resolveReport): Remove takes a message,
// post or comment down for everyone (a person can't be removed, so it's taken
// as Mark handled); either closes every open report on the same thing. 404 for
// a report that isn't on this team, 403 for one about anyone on the staff
// (BenchTalk reviews those), 409 when someone already closed it (show the message, reload).
const Body = z.object({ action: z.enum(["remove", "dismiss"]) });

export const loader = postOnly("teams.reports.report");

export const action = apiRoute("teams.reports.report", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const reportId = parseId(params.reportId);
  if (!reportId) return apiError(404, "not_found", "That report isn't on this team");
  const result = await resolveReport(team.id, reportId, user.id, b.action);
  if (result === "missing") return apiError(404, "not_found", "That report isn't on this team");
  if (result === "staff") return apiError(403, "forbidden", "This report is about someone on the team's staff, so BenchTalk reviews it");
  if (result === "closed") return apiError(409, "conflict", "That report is already closed");
  return Response.json(reportsJson(await listReports(team.id, user.id)));
});

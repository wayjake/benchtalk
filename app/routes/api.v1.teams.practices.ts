import { apiError, apiRoute } from "~/utils/api.server";
import { readNewPracticeBody, requireScheduleStaff } from "~/utils/schedule-edit-api.server";
import { createPractices } from "~/utils/schedule-edit.server";

// POST /api/v1/teams/:teamId/practices { repeat: "once" | "weekly", startDate,
// endDate?, weekdays? (0 = Sunday), startTime?, endTime?, location?, notes?,
// arriveMinutes? } -> 201 { ids, count }
// One practice, or a weekly series from startDate through endDate on the
// weekdays picked, as the web's Add practice: families on the app get a push.
// A refusal is 400 with the form's message. Staff only.
export const loader = apiRoute("teams.practices", async () => apiError(405, "method_not_allowed", "Use POST."));

export const action = apiRoute("teams.practices.create", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, team } = await requireScheduleStaff(ctx);
  const result = await createPractices(team, user, await readNewPracticeBody(ctx.request));
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json({ ids: result.ids, count: result.ids.length }, { status: 201 });
});

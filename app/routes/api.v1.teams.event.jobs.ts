import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { JobBody, runStaffEventAction } from "~/utils/staff-event-api.server";

// POST /api/v1/teams/:teamId/events/:eventType/:eventId/jobs
// { title, details?, timing?, mode?, spots? } -> 201 the event page.
// A new job on the event, checked like the web's job form (readJobForm):
// 400 with its message when the name is missing or spots aren't 1 to 20.
export const loader = apiRoute("teams.event.jobs", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

export const action = apiRoute("teams.event.jobs.add", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const b = await readBody(ctx.request, JobBody);
  return runStaffEventAction(ctx, "addJob", b, 201);
});

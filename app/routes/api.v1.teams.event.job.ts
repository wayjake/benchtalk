import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { JobBody, runStaffEventAction } from "~/utils/staff-event-api.server";

// PATCH /api/v1/teams/:teamId/events/:eventType/:eventId/jobs/:jobId
// { title, details?, timing?, mode?, spots? } -> 200 the event page (the whole
// job, as the web's form sends it). DELETE -> 200 the event page, the job and
// its spots gone. 404 when the job isn't on this event.
export const loader = apiRoute("teams.event.job", async () => apiError(405, "method_not_allowed", "Use PATCH or DELETE."), { allowOutdated: true });

export const action = apiRoute("teams.event.job.change", async (ctx) => {
  const jobId = ctx.params.jobId;
  if (ctx.request.method === "DELETE") return runStaffEventAction(ctx, "deleteJob", { jobId });
  if (ctx.request.method !== "PATCH") return apiError(405, "method_not_allowed", "Use PATCH or DELETE.");
  return runStaffEventAction(ctx, "editJob", async () => ({ ...(await readBody(ctx.request, JobBody)), jobId }));
});

import { apiError, apiRoute } from "~/utils/api.server";
import { runStaffEventAction } from "~/utils/staff-event-api.server";

// DELETE /api/v1/teams/:teamId/events/:eventType/:eventId/jobs/:jobId/holders/:signupId
// -> 200 the event page. Takes anyone off a job, as staff can on the web.
// 400 when they're already off it.
export const loader = apiRoute("teams.event.job.holder", async () => apiError(405, "method_not_allowed", "Use DELETE."), { allowOutdated: true });

export const action = apiRoute("teams.event.job.holder.remove", async (ctx) => {
  if (ctx.request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  return runStaffEventAction(ctx, "unassign", { signupId: ctx.params.signupId });
});

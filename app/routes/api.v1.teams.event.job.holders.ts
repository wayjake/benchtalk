import { z } from "zod";
import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { runStaffEventAction } from "~/utils/staff-event-api.server";

// POST /api/v1/teams/:teamId/events/:eventType/:eventId/jobs/:jobId/holders
// { who } -> 201 the event page. Puts a family or a staff member on the job;
// `who` is a key from the event's `assignable` list. A family put on an
// upcoming job gets a push, as on the web. 409 conflict when it's full or
// they're already on it.
export const loader = apiRoute("teams.event.job.holders", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

const Body = z.object({ who: z.string().min(1) });

export const action = apiRoute("teams.event.job.holders.add", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  return runStaffEventAction(ctx, "assign", async () => ({ who: (await readBody(ctx.request, Body)).who, jobId: ctx.params.jobId }), 201);
});

import { z } from "zod";
import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { requireStaffEvent, runStaffEventAction } from "~/utils/staff-event-api.server";

// POST /api/v1/teams/:teamId/events/:eventType/:eventId/jobs/:jobId/reminders
// { to: "holders" | "volunteers" } -> 200 { message, ...the event page }.
// "holders" pushes the people on the job (Remind); "volunteers" asks families
// to take the open spots (Ask families to sign up). App pushes only, as on the
// web, so families not on the app aren't reached; `message` says how many were.
// 400 once the event is over or cancelled.
export const loader = apiRoute("teams.event.job.reminders", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

const Body = z.object({ to: z.enum(["holders", "volunteers"]) });

export const action = apiRoute("teams.event.job.reminders.send", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  // The staff check first, then the body: which reminder decides the action
  await requireStaffEvent(ctx);
  const b = await readBody(ctx.request, Body);
  return runStaffEventAction(ctx, b.to === "holders" ? "remindJob" : "askJob", { jobId: ctx.params.jobId });
});

import { z } from "zod";
import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { runStaffEventAction } from "~/utils/staff-event-api.server";

// PUT /api/v1/teams/:teamId/events/:eventType/:eventId/rsvps { playerId, status }
// -> 200 the event page. Staff answering for a family, as on the web's event
// page: any player on the team that day. The app shows it only while the event
// is ahead and not cancelled (`canAnswer`), as the web does.
export const loader = apiRoute("teams.event.rsvps", async () => apiError(405, "method_not_allowed", "Use PUT."), { allowOutdated: true });

const Body = z.object({ playerId: z.string().uuid(), status: z.enum(["yes", "maybe", "no"]) });

export const action = apiRoute("teams.event.rsvps.set", async (ctx) => {
  if (ctx.request.method !== "PUT") return apiError(405, "method_not_allowed", "Use PUT.");
  const b = await readBody(ctx.request, Body);
  return runStaffEventAction(ctx, "rsvp", b);
});

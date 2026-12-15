import { apiRoute } from "~/utils/api.server";
import { requireStaffEvent, staffEventBody } from "~/utils/staff-event-api.server";

// GET /api/v1/teams/:teamId/events/:eventType/:eventId -> 200 the event page
// for staff: who's coming (each player's answer and who gave it), the jobs
// with who has each, and who a job can be given to. The web's event page
// (team.rsvps.tsx) loads the same (staff-event.server.ts). 404 for anyone not
// on the team's staff, or an event that isn't the team's.
export const loader = apiRoute("teams.event", async (ctx) => {
  const { team, event } = await requireStaffEvent(ctx);
  return Response.json(await staffEventBody(team, event));
});

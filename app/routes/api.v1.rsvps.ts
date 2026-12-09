import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { answerRsvp } from "~/utils/family-schedule.server";

// PUT /api/v1/rsvps { playerId, eventType, eventId, status } -> 200 { rsvp }
// One kid's answer to a game or practice: the same rules as the web's family
// schedule (their own kid, upcoming, not cancelled, a guest up to their last
// day), and coaches get a push when someone drops out.
export const loader = apiRoute("rsvps", async () => apiError(405, "method_not_allowed", "Use PUT."), { allowOutdated: true });

const Body = z.object({
  playerId: z.string().uuid(),
  eventType: z.enum(["game", "practice"]),
  eventId: z.string().uuid(),
  status: z.enum(["yes", "maybe", "no"]),
});

export const action = apiRoute("rsvps.set", async ({ request, client }) => {
  if (request.method !== "PUT") return apiError(405, "method_not_allowed", "Use PUT.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const result = await answerRsvp(user.id, await getKids(user.id), b);
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json({ rsvp: { playerId: b.playerId, eventType: b.eventType, eventId: b.eventId, status: result.status, byMe: true, byName: null } });
});

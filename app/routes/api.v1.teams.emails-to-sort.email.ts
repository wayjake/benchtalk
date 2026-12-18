import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { ignoreEmail, sortEmail, sorterFor } from "~/utils/emails-to-sort.server";
import { parseId } from "~/utils/ids";

// POST /api/v1/teams/:teamId/emails-to-sort/:emailId
//   { "action": "move", "familyEmail" } -> 200 { conversationId }
//   { "action": "ignore" }              -> 200 { ignored: true }
// Move puts the email in this staff member's own private thread with that
// family (whoever sorts it answers it), as the web's Move; open the thread
// with `conversationId`. Ignore leaves it out of the list for good. 400 for a
// family that isn't on the team, 404 when the email is gone (sorted or ignored
// already, or not one this person can see) or the person isn't on the staff.
const Body = z.discriminatedUnion("action", [
  z.object({ action: z.literal("move"), familyEmail: z.string().min(1).max(320) }),
  z.object({ action: z.literal("ignore") }),
]);

export const loader = postOnly("teams.emails-to-sort.email");

export const action = apiRoute("teams.emails-to-sort.email", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const sorter = await sorterFor(user.id);
  const emailId = parseId(params.emailId);
  if (b.action === "ignore") {
    if (!(await ignoreEmail(sorter, team.id, emailId))) return apiError(404, "not_found", "That email is already sorted");
    return Response.json({ ignored: true });
  }
  const sorted = await sortEmail(sorter, team.id, emailId, b.familyEmail);
  if ("error" in sorted) return apiError(sorted.status, sorted.status === 404 ? "not_found" : "bad_request", sorted.error);
  return Response.json({ conversationId: sorted.conversationId });
});

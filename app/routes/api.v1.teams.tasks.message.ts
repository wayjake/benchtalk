import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { taskMessage } from "~/utils/staff-tasks.server";
import { teamWords } from "~/utils/team-words";

// POST /api/v1/teams/:teamId/tasks/message { email } -> 200 { conversationId, draft }
// Message on the Tasks board: your own private thread with that family (made
// if it's new) and what they still have to do, written out for the box, for
// the coach to edit and send. `draft` is null when nothing's open any more.
// Nothing is sent. 404 for a family not on the team.
const Body = z.object({ email: z.string().max(320) });

export const loader = postOnly("teams.tasks.message");

export const action = apiRoute("teams.tasks.message", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const result = await taskMessage(request, team.id, user.id, b.email);
  if (!result) return apiError(404, "not_found", `That ${teamWords(team.kind).family} isn't on this team.`);
  return Response.json(result);
});

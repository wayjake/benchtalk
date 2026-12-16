import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { pickerOptions } from "~/utils/groups.server";
import { pickerOptionJson } from "~/utils/conversation-json";

// GET /api/v1/teams/:teamId/people -> 200 { teamId, people }
// Who a staff member can start a conversation with, as the web's New message
// picker lists them: the rest of the staff, then the families (or players).
// Families are keyed by an opaque hash, never an email. Start one with
// POST /teams/:teamId/conversations { keys, name }.
export const loader = apiRoute("teams.people", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json({ teamId: team.id, people: (await pickerOptions(team.id, user.id)).map(pickerOptionJson) });
});

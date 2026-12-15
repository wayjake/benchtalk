import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { pickerOptions } from "~/utils/groups.server";
import { pickerOptionJson } from "~/utils/conversation-json";
import { parseId } from "~/utils/ids";

// GET /api/v1/family/people?teamId=<id> -> 200 { teamId, people }
// Who a family can start a conversation with on one team, as the web's New
// message picker lists them: the team's staff, then the other families (or,
// on an adult team, the other players). Families are keyed by an opaque hash,
// never an email. Without teamId, their first team. Start one with
// POST /family/conversations { teamId, keys, name }.
export const loader = apiRoute("family.people", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const teamIds = [...new Set((await getKids(user.id)).map((k) => k.teamId))];
  const asked = new URL(request.url).searchParams.get("teamId");
  const teamId = asked == null ? teamIds[0] : parseId(asked);
  if (!teamId || !teamIds.includes(teamId)) return apiError(404, "not_found", "You're not on that team.");
  return Response.json({ teamId, people: (await pickerOptions(teamId, user.id)).map(pickerOptionJson) });
});

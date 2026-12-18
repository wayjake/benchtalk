import { apiError, apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { familyDetailApiJson } from "~/utils/families.server";

// GET /api/v1/teams/:teamId/families/family?email=<email> -> 200 { email, label, key, players, badge, reach, upcoming, announcements, notes, ... }
// One family's page, the web's family panel: who they are, how a message
// reaches them, their kids' answers for the next two weeks, how they took
// recent announcements, and how many notes staff keep on them (read and add
// them with /teams/:teamId/family-notes?family=<notes.email>). `key` starts
// your private thread with them (POST /teams/:teamId/conversations { keys: [key] }).
// 404 for a family not on the team or anyone not on its staff.
export const loader = apiRoute("teams.families.family", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team, role } = await requireApiStaff(user.id, params.teamId);
  const email = new URL(request.url).searchParams.get("email")?.trim().toLowerCase();
  if (!email) return apiError(400, "bad_request", "Say which family: ?email=<email>.");
  const json = await familyDetailApiJson(request, team, role === "owner", email);
  if (!json) return apiError(404, "not_found", "That family isn't on this team.");
  return Response.json(json);
});

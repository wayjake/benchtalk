import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { setFamilyRole } from "~/utils/families.server";

// POST /api/v1/teams/:teamId/families/role { email, role } -> 200 { message }
// The owner gives a parent already on the app a staff role (`coach`,
// `assistant-coach`, `team-manager`) or takes it away (`parent`), as the web's
// Families page. 403 for anyone but the owner; 400 for a family not on the app.
const Body = z.object({ email: z.string().min(1).max(320), role: z.string().max(40) });

export const action = apiRoute("teams.families.role", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team, role } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const result = await setFamilyRole({ team, owner: user, isOwner: role === "owner", email: b.email, value: b.role });
  if ("error" in result) return apiError(result.status, result.status === 403 ? "forbidden" : "bad_request", result.error);
  return Response.json({ message: result.roleChanged });
});

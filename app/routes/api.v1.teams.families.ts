import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { familiesApiJson } from "~/utils/families.server";

// GET /api/v1/teams/:teamId/families -> 200 { adult, isOwner, households, missing, inviteAll, words }
// The web's Families page (roster.families): each household (players who
// share the same parents) with a line per parent or guardian: whether they're
// on the app, their staff role, the invite button's words, their invite link
// (a coach invite's only for the owner) and, for the owner, the roles they can
// pick once that parent is on the app. `missing` are players nobody can be
// invited for yet. 404 for anyone not on the team's staff.
export const loader = apiRoute("teams.families", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team, role } = await requireApiStaff(user.id, params.teamId);
  return Response.json(await familiesApiJson(request, team, role === "owner"));
});

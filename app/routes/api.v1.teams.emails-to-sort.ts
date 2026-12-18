import { apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { emailsToSort, sorterFor } from "~/utils/emails-to-sort.server";
import { emailsToSortJson } from "~/utils/sorting-json";

// GET /api/v1/teams/:teamId/emails-to-sort -> 200 { emails, families, words }
// Emails that came in for no clear family, newest first (at most 50), as the
// web's "Emails to sort" card: who sent it, the start of what they wrote,
// whether the sender was verified and whether it's an auto-reply. `families`
// are the team's families to move one to, by label. Admins also get email that
// matched no team. Move or ignore one with POST .../emails-to-sort/:emailId.
// 404 for anyone not on the team's staff.
export const loader = apiRoute("teams.emails-to-sort", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const { kind, emails, families } = await emailsToSort(await sorterFor(user.id), team.id);
  return Response.json(emailsToSortJson(emails, families, kind));
});

import { apiError, apiRoute, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { deleteFamilyNote, familyNotesView } from "~/utils/announcements.server";
import { familyNotesJson } from "~/utils/sorting-json";
import { parseId } from "~/utils/ids";
import { teamKindOf } from "~/utils/team-words";

// DELETE /api/v1/teams/:teamId/family-notes/:noteId?family=<email> -> 200 { family, notes, max, words }
// Deletes one of your own notes, as the web's (deleteFamilyNote): someone
// else's stays, quietly, and so does one that's already gone. Answers with the
// family's notes as they are now. 404 for anyone not on the team's staff.
export const loader = apiRoute("teams.family-notes.note", async () => apiError(405, "method_not_allowed", "Use DELETE."));

export const action = apiRoute("teams.family-notes.delete", async ({ request, params, client }) => {
  if (request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const family = new URL(request.url).searchParams.get("family")?.trim().toLowerCase();
  if (!family) return apiError(400, "bad_request", "Say which family: ?family=<email>.");
  const noteId = parseId(params.noteId);
  if (noteId) await deleteFamilyNote(team.id, noteId, user.id);
  return Response.json(familyNotesJson(family, await familyNotesView(team.id, family), user.id, teamKindOf(team.kind)));
});

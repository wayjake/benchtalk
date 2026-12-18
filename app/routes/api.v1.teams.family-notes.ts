import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { addFamilyNote, familyNotesView } from "~/utils/announcements.server";
import { familyNotesJson, NOTE_MAX } from "~/utils/sorting-json";
import { teamKindOf } from "~/utils/team-words";

// Coaches' private notes on one family, keyed by the family's email as on the
// web (FamilyNotes): any staff member reads and adds them, and deletes their
// own. Families never get them. The email is a private thread's
// `conversation.family.email` or an announcement recipient's `email`.
//
// GET  /api/v1/teams/:teamId/family-notes?family=<email> -> 200 { family, notes, max, words }
// POST /api/v1/teams/:teamId/family-notes { family, body } -> 201, the same, with the new note first
// 400 for a missing family or an empty note; 404 for anyone not on the team's staff.
function familyParam(request: Request) {
  const family = new URL(request.url).searchParams.get("family")?.trim().toLowerCase();
  if (!family) throw apiError(400, "bad_request", "Say which family: ?family=<email>.");
  return family;
}

export const loader = apiRoute("teams.family-notes", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const family = familyParam(request);
  return Response.json(familyNotesJson(family, await familyNotesView(team.id, family), user.id, teamKindOf(team.kind)));
});

const Body = z.object({ family: z.string().min(1).max(320), body: z.string().max(NOTE_MAX + 1000) });

export const action = apiRoute("teams.family-notes.add", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const family = b.family.trim().toLowerCase();
  if (!family) return apiError(400, "bad_request", "Say which family.");
  if (!(await addFamilyNote(team.id, family, user.id, b.body))) return apiError(400, "bad_request", "Write a note first.");
  return Response.json(familyNotesJson(family, await familyNotesView(team.id, family), user.id, teamKindOf(team.kind)), { status: 201 });
});

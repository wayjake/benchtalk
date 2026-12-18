import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { deleteHousehold, householdApiJson, householdEmails, inviteSummary, saveFamilyHousehold } from "~/utils/families.server";
import { parseId, parseIds } from "~/utils/ids";

// Add family and Edit family on a youth team (an adult team's players are
// edited as players: 400), the web's team.families.edit.tsx.
//
// GET    /api/v1/teams/:teamId/families/household?email=<email>  -> 200 the form: guardians, playerIds, roster, roles, words
// GET    /api/v1/teams/:teamId/families/household?playerId=<id>  -> 200 a new family's form, that player picked
// POST   /api/v1/teams/:teamId/families/household { guardians, playerIds, guests?, invite } -> 200 { emails, message, invited }
// DELETE /api/v1/teams/:teamId/families/household?email=<email>  -> 204, every parent and guardian of the household off the team
//
// A guardian with `originalEmail` null is new; `remove: true` takes one off.
// `role` (the owner's only) is a staff role or "parent"; left out, their role
// stays as it is. `guests` lists the players whose guest choice the form
// showed; anyone not in it keeps their guest days. `invite` is Save and
// invite: every parent who hasn't had a working invite yet gets one (email,
// so never retried by the app). A refusal is 400 with a message to show.
const Guardian = z.object({
  originalEmail: z.string().max(320).nullable().optional(),
  name: z.string().max(200),
  email: z.string().max(320),
  phone: z.string().max(40).optional(),
  remove: z.boolean().optional(),
  role: z.string().max(40).nullable().optional(),
});
const Body = z.object({
  guardians: z.array(Guardian).min(1).max(20),
  playerIds: z.array(z.string().max(40)).max(60),
  guests: z.array(z.object({ playerId: z.string().max(40), guest: z.boolean(), lastDay: z.string().max(20).optional() })).max(60).optional(),
  invite: z.boolean().optional(),
});

async function staffOnYouthTeam(request: Request, client: Parameters<typeof requireApiUser>[1], teamId: string | undefined) {
  const user = await requireApiUser(request, client);
  const access = await requireApiStaff(user.id, teamId);
  if (access.team.kind === "adult") throw apiError(400, "bad_request", "An adult team's players are edited as players, on the Roster.");
  return { user, ...access };
}

export const loader = apiRoute("teams.families.household", async ({ request, params, client }) => {
  const { team, role } = await staffOnYouthTeam(request, client, params.teamId);
  const search = new URL(request.url).searchParams;
  const email = search.get("email")?.trim().toLowerCase() || null;
  const json = await householdApiJson(team, role === "owner", { email, playerId: parseId(search.get("playerId")) });
  if (!json) return apiError(404, "not_found", "That family isn't on this team.");
  return Response.json(json);
});

export const action = apiRoute("teams.families.household.save", async ({ request, params, client }) => {
  const { user, team, role } = await staffOnYouthTeam(request, client, params.teamId);

  if (request.method === "DELETE") {
    const email = new URL(request.url).searchParams.get("email")?.trim().toLowerCase();
    if (!email) return apiError(400, "bad_request", "Say which family: ?email=<email>.");
    // The household is worked out here, never taken from the app
    const emails = await householdEmails(team.id, team.coachId, email);
    if (!emails) return apiError(404, "not_found", "That family isn't on this team.");
    await deleteHousehold(team.id, emails);
    return new Response(null, { status: 204 });
  }
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST or DELETE.");

  const b = await readBody(request, Body);
  const playerIds = parseIds(b.playerIds);
  const result = await saveFamilyHousehold({
    request,
    team,
    actor: user,
    isOwner: role === "owner",
    guardians: b.guardians.map((g) => ({
      originalEmail: g.originalEmail?.trim() || null,
      name: g.name,
      email: g.email,
      phone: g.phone ?? "",
      remove: g.remove === true,
      role: g.role ?? null,
    })),
    playerIds,
    guests: (b.guests ?? []).flatMap((g) => {
      const playerId = parseId(g.playerId);
      return playerId ? [{ playerId, guest: g.guest, lastDay: g.lastDay ?? "" }] : [];
    }),
    invite: b.invite === true,
  });
  if ("error" in result) return apiError(result.status, result.status === 403 ? "forbidden" : "bad_request", result.error);

  const invited = result.invited
    ? inviteSummary([
        ...Array.from({ length: result.invited.sent }, () => ({ result: "sent" as const })),
        ...Array.from({ length: result.invited.linkOnly }, () => ({ result: "link-only" as const })),
      ])
    : null;
  return Response.json({
    emails: result.emails,
    message: [result.roleNotes.join(" "), invited].filter(Boolean).join(" ") || null,
    invited: result.invited,
  });
});

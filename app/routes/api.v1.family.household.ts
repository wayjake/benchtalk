import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { addFamilyMember, familyHouseholds, inviteFamilyMember, removeFamilyMember } from "~/utils/family-household.server";

// Your family, as on the web's Settings (FamilyMembersCard): per youth team the
// kids and the parents and guardians who can see them. Families add another
// parent (who gets an invite email), send a new invite, or remove one, with no
// coach approval; the rules are family-household.server.ts's, shared with the web.
//
// GET  /api/v1/family/household -> { households }
// POST /api/v1/family/household { teamId, action: "add", name, email }
//                               { teamId, action: "invite" | "remove", email }
//      -> 200 { message, warning, households }; a refusal is 400 with a message to show

async function householdTeams(userId: string) {
  // Adult teams have no parents to add: the player is the person signed in
  const kids = (await getKids(userId)).filter((k) => k.teamKind !== "adult");
  return [...new Map(kids.map((k) => [k.teamId, { teamId: k.teamId, teamName: k.teamName }])).values()];
}

async function householdsJson(userId: string) {
  const households = await familyHouseholds(userId, await householdTeams(userId));
  return households.map((h) => ({
    teamId: h.teamId,
    teamName: h.teamName,
    kids: h.kids.map((k) => ({ id: k.id, name: k.name })),
    members: h.members.map((m) => ({ email: m.email, name: m.name, status: m.status, isYou: m.isYou, staff: m.staff })),
  }));
}

export const loader = apiRoute("family.household", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  return Response.json({ households: await householdsJson(user.id) });
});

const Body = z.discriminatedUnion("action", [
  z.object({ action: z.literal("add"), teamId: z.string().uuid(), name: z.string().max(100), email: z.string().max(254) }),
  z.object({ action: z.literal("invite"), teamId: z.string().uuid(), email: z.string().max(254) }),
  z.object({ action: z.literal("remove"), teamId: z.string().uuid(), email: z.string().max(254) }),
]);

export const action = apiRoute("family.household.change", async ({ request, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  if (!(await householdTeams(user.id)).some((t) => t.teamId === b.teamId)) {
    return apiError(404, "not_found", "You're not on that team.");
  }
  const result =
    b.action === "add"
      ? await addFamilyMember(request, user, b.teamId, { name: b.name, email: b.email })
      : b.action === "invite"
        ? await inviteFamilyMember(request, user, b.teamId, b.email)
        : await removeFamilyMember(user, b.teamId, b.email);
  if (!result.ok) return apiError(400, "bad_request", result.error);
  return Response.json({ message: result.message, warning: result.warning ?? false, households: await householdsJson(user.id) });
});

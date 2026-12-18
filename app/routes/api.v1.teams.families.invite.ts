import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { inviteFamilies, inviteSummary } from "~/utils/families.server";

// POST /api/v1/teams/:teamId/families/invite { email } | { all: true } -> 200 { summary, outcomes }
// Invites one family (Invite, Resend, Send new link or Link new kids), or every
// family still waiting for one, as the web's buttons. A parent invited as staff
// gets their coach invite again, which only the owner sends (403). Each
// outcome's `result` is sent, link-only (no email went out: share `url`),
// linked (already on the app, more kids linked) or no-players. Sends email:
// the app never retries it by itself. 404 for a family not on the team.
const Body = z.union([z.object({ email: z.string().min(1).max(320) }), z.object({ all: z.literal(true) })]);

export const action = apiRoute("teams.families.invite", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team, role } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const result = await inviteFamilies({ request, team, inviter: user, isOwner: role === "owner", which: "all" in b ? "all" : { email: b.email } });
  if ("error" in result) return apiError(result.status, result.status === 403 ? "forbidden" : result.status === 404 ? "not_found" : "bad_request", result.error);
  return Response.json({ summary: inviteSummary(result.outcomes), outcomes: result.outcomes.map((o) => ({ email: o.email, result: o.result, url: o.url ?? null })) });
});

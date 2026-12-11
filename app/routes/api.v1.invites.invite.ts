import { apiError, apiRoute } from "~/utils/api.server";
import { getParentInviteByCode } from "~/utils/parent-invites.server";
import { logEvent } from "~/utils/log.server";

// GET /api/v1/invites/:code -> 200 { invite }. No sign-in: a family opens their
// invite link (a Universal Link on /join/<code>) before they have an account.
// It shows what the web's /join page shows, no more: the team, who invited them,
// their kids and the email it was sent to (the app sends the sign-in code there).
// Used, expired and replaced invites answer 200 with their `state`; only an
// unknown code is 404.
export const loader = apiRoute("invites.get", async ({ params }) => {
  const found = params.code ? await getParentInviteByCode(params.code) : null;
  if (!found) {
    logEvent("invite.family.viewed", { state: "invalid", via: "app" });
    return apiError(404, "not_found", "This invite link isn't valid. Ask your coach to send a new one.");
  }
  logEvent("invite.family.viewed", { invite: found.invite.id, team: found.invite.teamId, state: found.state, via: "app" });
  return Response.json({
    invite: {
      state: found.state,
      team: { name: found.teamName, kind: found.teamKind },
      coachName: found.coachName,
      kids: found.kids.map((k) => k.name),
      email: found.invite.email,
    },
  });
});

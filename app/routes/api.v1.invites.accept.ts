import { apiError, apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { acceptParentInvite, getParentInviteByCode } from "~/utils/parent-invites.server";
import { wrongAccountForInvite } from "~/utils/family-invite";
import { logEvent } from "~/utils/log.server";

// POST /api/v1/invites/:code/accept -> 200 { team: { name }, linked }. Signed in
// only: an invite code never signs anyone in, so a forwarded link can't open
// someone's account. Signed out, the app first signs in with the emailed code
// (which links the kids by email too), then accepts. Like the web's /join, a
// youth team's kids go to whoever is signed in; an adult team's invite only to
// the invited email (403). 409 when it's used, expired or replaced; then GET
// says which.
export const loader = postOnly("invites.accept");

export const action = apiRoute("invites.accept", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = params.code ? await getParentInviteByCode(params.code) : null;
  if (!found) return apiError(404, "not_found", "This invite link isn't valid. Ask your coach to send a new one.");
  if (found.state !== "pending") {
    logEvent("invite.family.refused", { invite: found.invite.id, user: user.id, state: found.state, via: "app" }, "warn");
    const messages = {
      accepted: "This invite has already been used.",
      expired: "This invite has expired. Ask your coach to send a new one.",
      revoked: "A newer invite was sent to your email. Use the link in that one.",
    } as const;
    return apiError(409, "conflict", messages[found.state]);
  }
  if (wrongAccountForInvite(found.teamKind, found.invite.email, user.email)) {
    logEvent("invite.family.refused", { invite: found.invite.id, user: user.id, reason: "wrong_account", via: "app" }, "warn");
    return apiError(403, "forbidden", `This invite is for ${found.invite.email}. Sign out, then open the link again to join with that email.`);
  }
  const accepted = await acceptParentInvite(params.code!, user.id);
  if (!accepted) return apiError(409, "conflict", "This invite has already been used.");
  return Response.json({ team: { name: found.teamName }, linked: accepted.linkedCount });
});

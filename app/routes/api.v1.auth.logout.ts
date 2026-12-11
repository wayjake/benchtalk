import { apiRoute, postOnly, requireApiUser, revokeSession } from "~/utils/api.server";
import { deleteSessionTokens } from "~/utils/push.server";

// POST /api/v1/auth/logout -> 204. Revokes this device's token only, and
// forgets its push token, so the phone stops getting this person's pushes.
export const loader = postOnly("auth.logout");

export const action = apiRoute("auth.logout", async ({ request, client }) => {
  const { sessionId } = await requireApiUser(request, client);
  await revokeSession(sessionId);
  await deleteSessionTokens(sessionId);
  return new Response(null, { status: 204 });
});
